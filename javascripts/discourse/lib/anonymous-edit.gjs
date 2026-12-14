import { tracked } from "@glimmer/tracking";
import { BasePlugin } from "@uppy/core";
import { ajax } from "discourse/lib/ajax";
import { extractError } from "discourse/lib/ajax-error";
import Composer from "discourse/models/composer";

// 一次開啟只保留一份原始版本，避免即時更新把過期的內容當作最新版。
const sessions = new WeakMap();

class AnonymousEdit {
  @tracked checked = false;
  @tracked pendingImages = 0;

  constructor(model) {
    this.model = model;
    this.postId = model.post.id;
    this.initialSequence = model.draftSequence;
    this.version = model.post.version;
    this.updatedAt = model.post.updated_at;
  }

  get enabled() {
    return this.checked;
  }

  set enabled(value) {
    if (this.checked === value) {
      return;
    }
    if (value) {
      this.previousDisableDrafts = this.model.disableDrafts;
    }
    this.checked = value;
    this.model.set("disableDrafts", value || !!this.previousDisableDrafts);
  }
}

function eligible(model) {
  return model?.action === Composer.EDIT &&
    model.post?.ark_wiki_can_edit_anonymously === true;
}

export function anonymousState(model) {
  const state = sessions.get(model);
  if (state && model.action === Composer.EDIT && model.post?.id === state.postId) {
    return state;
  }
  if (!eligible(model) || model.loading) {
    return null;
  }
  const session = new AnonymousEdit(model);
  sessions.set(model, session);
  return session;
}

// 在 Uppy 接收檔案前分流，避免原生上傳先以本人帳號查重或寫入。
class AnonymousUploadGuard extends BasePlugin {
  static pluginId = "ArkWikiAnonymousUploadGuard";
  static pluginType = "preprocessor";

  constructor(uppy, options) {
    super(uppy, options);
    this.id = AnonymousUploadGuard.pluginId;
    this.type = "modifier";
  }

  install() {
    this.original = this.uppy.opts.onBeforeFileAdded;
    this.guard = (...args) => {
      const state = anonymousState(this.opts.composer.model);
      if (state?.enabled) {
        if (state.model.composeState !== Composer.SAVING) {
          this.uploadImage(state, args[0].data);
        }
        return false;
      }
      return this.original(...args);
    };
    this.uppy.setOptions({ onBeforeFileAdded: this.guard });
  }

  async uploadImage(state, file) {
    const { composer, dialog } = this.opts;
    if (!["image/jpeg", "image/png", "image/webp"].includes(file.type)) {
      dialog.alert("匿名編輯只支援 JPG、PNG 或靜態 WebP 圖片。");
      return;
    }
    const data = new FormData();
    data.append("file", file, "image");
    state.pendingImages++;
    try {
      const image = await ajax(`/ark-wiki/posts/${state.postId}/anonymous-images.json`, {
        type: "POST",
        data,
        processData: false,
        contentType: false,
      });
      if (anonymousState(composer.model) === state && state.enabled) {
        composer.appEvents.trigger(
          "composer:insert-block",
          `![圖片|${image.width}x${image.height}](${image.short_url})`
        );
      }
    } catch (error) {
      dialog.alert(extractError(error, "圖片上傳失敗，請稍後再試。"));
    } finally {
      state.pendingImages--;
    }
  }

  uninstall() {
    if (this.uppy.opts.onBeforeFileAdded === this.guard) {
      this.uppy.setOptions({ onBeforeFileAdded: this.original });
    }
  }
}

export function installAnonymousPrivacy(api) {
  api.registerBehaviorTransformer("composer-open", ({ context, next }) => {
    const model = context.composer;
    const previous = sessions.get(model);
    if (previous?.enabled) {
      previous.enabled = false;
    }
    sessions.delete(model);
    return next();
  });

  // 容許在輸入後才勾選，故由開啟百科首帖起已不廣播本人正在編輯。
  const composer = api.container.lookup("service:composer");
  if (api.container.factoryFor("service:composer-presence-manager")) {
    api.modifyClass("service:composer-presence-manager", (Base) =>
      class extends Base {
        notifyState(name, ...args) {
          const model = composer.model;
          if (eligible(model) && name === `/discourse-presence/edit/${model.post.id}`) {
            return this.leave();
          }
          return super.notifyState(name, ...args);
        }
      }
    );
  }

  api.addComposerUploadPreProcessor(AnonymousUploadGuard, () => ({
    composer,
    dialog: api.container.lookup("service:dialog"),
  }));
}
