import { extractError } from "discourse/lib/ajax-error";
import { ajax } from "discourse/lib/ajax";
import { applyValueTransformer } from "discourse/lib/transformer";
import Composer from "discourse/models/composer";
import { anonymousState } from "./anonymous-edit";

const ANONYMOUS_REVISION_PATH = (postId) =>
  `/ark-wiki/posts/${postId}/anonymous-revisions.json`;

const MESSAGES = {
  changedFields: (fields) =>
    `匿名編輯只提交正文；以下變更未提交：${fields.join(
      "、"
    )}。請先復原這些欄位，再儲存正文。`,
  failed: "匿名儲存失敗，本文與匿名選項已保留，請稍後再試。",
  stale:
    "條目已有更新。請先複製你的修改，再重新開啟編輯器合併最新內容。",
};

export function installAnonymousSave(api) {
  // 所有原生儲存（按鈕、Ctrl/Cmd+Enter 快捷鍵）最終都經 service:composer#save。
  api.modifyClass("service:composer", (Base) =>
    class extends Base {
      // 勾選前排程的自動儲存仍可能觸發。
      _saveDraft(...args) {
        if (!anonymousState(this.model)?.enabled) {
          return super._saveDraft(...args);
        }
      }

      save(force, options = {}) {
        const model = this.model;
        const state = anonymousState(model);

        if (!state?.enabled) {
          return super.save(force, options);
        }

        return saveAnonymously(this, state, model);
      }
    }
  );
}

async function saveAnonymously(composerService, state, model) {
  if (composerService.disableSubmit || model.composeState === Composer.SAVING || !state.postId) {
    return;
  }

  if (state.pendingImages) {
    await composerService.dialog.alert("圖片仍在上傳，請稍後再儲存。");
    return;
  }
  const changedFields = nonBodyChanges(composerService, model);
  if (changedFields.length) {
    await composerService.dialog.alert(MESSAGES.changedFields(changedFields));
    return;
  }

  const cannotSubmit = applyValueTransformer(
    "composer-service-cannot-submit-post",
    model.cantSubmitPost,
    { model }
  );

  if (cannotSubmit) {
    markValidated(composerService, model);
    return;
  }

  const topic = model.topic;
  const postId = model.post?.id;
  const previousState = model.composeState;
  const raw = typeof model.reply === "string" ? model.reply : "";
  let pendingReview;

  model.set("composeState", Composer.SAVING);

  try {
    const response = await ajax(ANONYMOUS_REVISION_PATH(state.postId), {
      type: "POST",
      data: JSON.stringify({
        raw,
        version: state.version,
        base_updated_at: state.updatedAt,
      }),
      contentType: "application/json; charset=utf-8",
    });

    if (response?.success !== true) {
      throw response || {};
    }
    pendingReview = response.pending_review;
  } catch (error) {
    model.set("composeState", previousState);
    const message = error?.jqXHR?.status === 409
      ? MESSAGES.stale
      : extractError(error, MESSAGES.failed);
    await composerService.dialog.alert(message);
    return;
  }

  // 修訂由代理帳號寫入，原生流程只會清除代理的草稿。
  if (composerService.model === model) {
    if (model.draftSequence !== state.initialSequence || model.draftSaving) {
      try {
        await composerService.destroyDraft();
      } catch {
        await composerService.dialog.alert("匿名修訂已儲存，但未能清除之前的私人草稿。");
      }
    }
    model.clearState();
    composerService.appEvents.trigger("composer:edited-post");
    composerService.appEvents.trigger("composer:saved");
    composerService.close();
  }

  if (pendingReview) {
    await composerService.dialog.alert("這次修改包含新圖片，已送交審核。通過後才會更新條目。");
    return;
  }

  try {
    await topic?.postStream?.refreshPost(postId);
  } catch {
    await composerService.dialog.alert("匿名修訂已儲存，請重新整理頁面查看。");
  }
}

// 匿名 API 只收正文。標題、分類、標籤、特色連結、編輯原因等由原生流程提交，
// 若靜默忽略會令使用者以為已儲存，故先擋下並提示復原。
function nonBodyChanges(composerService, model) {
  const changes = [];

  if (composerService.editReason?.trim()) {
    changes.push("編輯原因");
  }

  if (model.canEditTitle && model.titleDirty) {
    changes.push("標題");
  }

  if (tagKey(model.tags) !== tagKey(model.originalTags ?? model.topic?.tags)) {
    changes.push("標籤");
  }

  if (Number(model.categoryId) !== Number(model.topic?.category_id ?? model.topic?.category?.id)) {
    changes.push("分類");
  }

  if (model.canEditTopicFeaturedLink && (model.featuredLink || null) !== (model.topic?.featured_link || null)) {
    changes.push("特色連結");
  }

  if (model.unlistTopic) {
    changes.push("取消列出");
  }

  if (model.noBump) {
    changes.push("不頂帖");
  }

  return changes;
}

function tagKey(tags) {
  if (!Array.isArray(tags)) {
    return "";
  }

  return tags
    .map((tag) => (typeof tag === "string" ? tag : tag?.name ?? ""))
    .filter(Boolean)
    .map((tag) => tag.toLowerCase())
    .sort()
    .join("\u0000");
}

function markValidated(service, model) {
  service.set("lastValidatedAt", Date.now());
  service.appEvents.trigger("composer-service:last-validated-at-updated", {
    model,
  });
}
