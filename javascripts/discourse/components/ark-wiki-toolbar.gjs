import SectionModal from "./ark-wiki-section-modal";
import { on } from "@ember/modifier";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import Component from "@glimmer/component";
import { action } from "@ember/object";
import { getOwner } from "@ember/owner";
import { service } from "@ember/service";
import Category from "discourse/models/category";
import HistoryModal from "discourse/components/modal/history";
import bodyClass from "discourse/helpers/body-class";
import routeAction from "discourse/helpers/route-action";
import DButton from "discourse/ui-kit/d-button";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import formatDate from "discourse/ui-kit/helpers/d-format-date";
import { i18n } from "discourse-i18n";
import {
  articleUpdatedAt,
  contributorCount,
  encyclopediaCategory,
  encyclopediaIndexTopicId,
  findIndexSection,
  isEncyclopediaFirstPost,
  requestIndexFilter,
} from "../lib/ark-wiki";

// 原生側欄只會在插入分組或切換路由時展開。原頁移動時沿用其暫時展開狀態，
// 讓下次切頁恢復用戶原先的摺疊偏好。分組名稱由 Documentation 產生。
function expandActivePath(sections, expanded, parent = "") {
  for (const Section of sections) {
    const section = new Section();
    const key = parent ? `${parent}/${section.name}` : section.name;
    const items = section.items ?? section.links?.map((link) => ({ link })) ?? [];
    if (items.some(({ link, section: child }) =>
      child ? expandActivePath([child], expanded, key) : link?.currentWhen === true
    )) {
      expanded.add(key);
      return true;
    }
  }
  return false;
}

export default class ArkWikiToolbar extends Component {
  static shouldRender(outletArgs) {
    return isEncyclopediaFirstPost(outletArgs?.post ?? outletArgs);
  }

  @service currentUser;
  @service modal;
  @service sidebarState;

  get post() {
    return this.args.outletArgs?.post ?? this.args.post;
  }

  get shouldShow() {
    return isEncyclopediaFirstPost(this.post);
  }

  get topic() {
    return this.post?.topic;
  }

  get indexEditorUrl() {
    if (this.currentUser?.admin && Number(this.topic?.id) === Number(settings.encyclopedia_index_topic_id)) {
      return `/c/${Category.slugFor(this.topic.category)}/edit/documentation`;
    }
    return null;
  }

  get indexTopicId() {
    return encyclopediaIndexTopicId();
  }

  get indexTopicUrl() {
    return this.indexTopicId === null ? null : `/t/${this.indexTopicId}`;
  }

  get isIndexTopic() {
    return this.indexTopicId !== null && Number(this.topic?.id) === this.indexTopicId;
  }

  // 百科目錄頁本身不需要回到目錄的導覽列。
  get showIndexNav() {
    return !!this.indexTopicUrl && !this.isIndexTopic;
  }

  get sectionInfo() {
    if (!this.showIndexNav) {
      return null;
    }

    return findIndexSection(encyclopediaCategory(this.post), this.topic?.id);
  }

  get indexSection() {
    return this.sectionInfo?.name;
  }

  get canManageSection() {
    return this.currentUser?.admin && this.topic?.category?.doc_sidebar_placement_enabled;
  }

  get needsSection() {
    const autoId = this.topic.category.doc_index_auto_section_id;
    return !this.sectionInfo || (autoId == null
      ? this.indexSection === "待分類"
      : this.sectionInfo.id === autoId);
  }

  @action
  openSectionModal() {
    const topic = this.topic;
    const sidebar = getOwner(this).lookup("service:doc-category-sidebar");
    this.modal.show(SectionModal, {
      model: {
        topic,
        onSaved: ({ doc_category_index }) => {
          // 沿用 Documentation 處理分類廣播的入口，即時更新麵包屑和側欄。
          const category = topic.category;
          category.set("doc_category_index", doc_category_index);
          sidebar?.maybeUpdateIndexContent?.({ categories: [category] });
          const { currentPanel, activeExpandedSections } = this.sidebarState;
          if (currentPanel?.key === "discourse-docs-sidebar" && activeExpandedSections) {
            expandActivePath(currentPanel.sections, activeExpandedSections);
          }
        },
      },
    });
  }

  get sectionUrl() {
    return this.indexSection
      ? `${this.indexTopicUrl}?q=${encodeURIComponent(this.indexSection)}`
      : null;
  }

  get isWiki() {
    return !!this.post?.wiki;
  }

  get isProtected() {
    return !this.isWiki;
  }

  get updatedAt() {
    return articleUpdatedAt(this.post);
  }

  get peopleCount() {
    return contributorCount(this.post);
  }

  get canEdit() {
    return !!this.post?.can_edit;
  }

  get canViewHistory() {
    return this.editCount > 0 && this.post?.can_view_edit_history !== false;
  }

  get editCount() {
    const version = Number(this.post?.version) || 1;
    return version > 1 ? version - 1 : 0;
  }

  get historyLabel() {
    if (this.editCount > 0) {
      return i18n(themePrefix("view_history_count"), {
        count: this.editCount,
      });
    }

    return i18n(themePrefix("view_history"));
  }

  get replyCount() {
    const topic = this.topic;
    if (!topic) {
      return 0;
    }

    const counted =
      topic.replyCount ??
      (topic.posts_count != null ? topic.posts_count - 1 : 0);
    return Math.max(0, counted);
  }

  get discussionHref() {
    const topic = this.topic;
    if (!topic?.url) {
      return null;
    }

    if (topic.highest_post_number > 1) {
      return `${topic.url}/${topic.highest_post_number}`;
    }

    return `${topic.url}#topic-footer-buttons`;
  }

  get discussionLabel() {
    if (this.replyCount > 0) {
      return i18n(themePrefix("discussion_count"), { count: this.replyCount });
    }

    return i18n(themePrefix("discussion"));
  }

  get hintKey() {
    if (this.isProtected) {
      return this.canEdit ? "protected_can_edit_hint" : "protected_hint";
    }

    if (!this.currentUser) {
      return "guest_hint";
    }

    if (!this.canEdit) {
      return "no_permission_hint";
    }

    return null;
  }

  get hintText() {
    return this.hintKey ? i18n(themePrefix(this.hintKey)) : null;
  }

  @action
  editPost() {
    const post = this.post;
    if (!post) {
      return;
    }

    getOwner(this).lookup("controller:topic")?.send("editPost", post);
  }

  @action
  openLinkedHistory() {
    if (window.location.hash === "#ark-wiki-history" && this.canViewHistory) {
      window.history.replaceState(window.history.state, "", window.location.pathname + window.location.search);
      this.showHistory();
    }
  }

  @action
  rememberIndexFilter(event) {
    // 只記下一般左鍵；開新分頁等情況交給瀏覽器處理。
    if (
      event.defaultPrevented ||
      event.button !== 0 ||
      event.metaKey ||
      event.ctrlKey ||
      event.shiftKey ||
      event.altKey
    ) {
      return;
    }

    requestIndexFilter(this.indexSection);
  }

  @action
  showHistory() {
    const post = this.post;
    if (!post || !this.canViewHistory) {
      return;
    }

    this.modal.show(HistoryModal, {
      model: {
        postId: post.id,
        postVersion: "latest",
        post,
        editPost: (editablePost) =>
          getOwner(this)
            .lookup("controller:topic")
            ?.send("editPost", editablePost),
      },
    });
  }

  <template>
    {{#if this.shouldShow}}
      {{bodyClass "ark-wiki-topic"}}
      <div
        class="ark-wiki-toolbar"
        {{didInsert this.openLinkedHistory}}
        role="region"
        aria-label={{i18n (themePrefix "toolbar_label")}}
      >
        {{#if this.showIndexNav}}
          <nav
            class="ark-wiki-toolbar__nav"
            aria-label={{i18n (themePrefix "index_nav_label")}}
          >
            <a class="ark-wiki-toolbar__nav-link" href={{this.indexTopicUrl}}>
              {{dIcon "chevron-left"}}
              <span>{{i18n (themePrefix "back_to_index")}}</span>
            </a>
            {{#if this.indexSection}}
              <span
                class="ark-wiki-toolbar__nav-separator"
                aria-hidden="true"
              >/</span>
              <a
                class="ark-wiki-toolbar__nav-link is-section"
                href={{this.sectionUrl}}
                {{on "click" this.rememberIndexFilter}}
              >
                {{this.indexSection}}
              </a>
            {{/if}}
            {{#if this.topic.title}}
              <span
                class="ark-wiki-toolbar__nav-separator"
                aria-hidden="true"
              >/</span>
              <span
                class="ark-wiki-toolbar__nav-current"
                aria-current="page"
              >{{this.topic.title}}</span>
            {{/if}}
            {{#if this.canManageSection}}
              <DButton
                class="btn-flat ark-wiki-toolbar__section-action"
                @action={{this.openSectionModal}}
                @icon={{if this.needsSection "plus" "pencil"}}
                @label={{if this.needsSection (themePrefix "assign_section") (themePrefix "change_section")}}
              />
            {{/if}}
          </nav>
        {{/if}}

        <div class="ark-wiki-toolbar__meta">
          {{#if this.isProtected}}
            <span class="ark-wiki-toolbar__badge is-protected">
              {{i18n (themePrefix "protected_badge")}}
            </span>
          {{/if}}
          {{#if this.updatedAt}}
            <span class="ark-wiki-toolbar__updated">
              {{formatDate this.updatedAt format="medium" leaveAgo="true"}}
              {{i18n (themePrefix "updated_suffix")}}
            </span>
          {{/if}}
          {{#if this.peopleCount}}
            <span class="ark-wiki-toolbar__people">
              {{i18n (themePrefix "contributors_count") count=this.peopleCount}}
            </span>
          {{/if}}
        </div>

        <div class="ark-wiki-toolbar__actions">
          {{#if this.indexEditorUrl}}
            <DButton
              class="btn-primary ark-wiki-toolbar__edit"
              @href={{this.indexEditorUrl}}
              @icon="book-open"
              @translatedLabel={{i18n (themePrefix "edit_index")}}
            />
          {{else if this.currentUser}}
            {{#if this.canEdit}}
              <DButton
                class="btn-primary ark-wiki-toolbar__edit"
                @action={{this.editPost}}
                @icon="pencil"
                @translatedLabel={{i18n (themePrefix "edit_article")}}
              />
            {{/if}}
          {{else if this.isWiki}}
            <DButton
              class="btn-primary ark-wiki-toolbar__login"
              @action={{routeAction "showLogin"}}
              @icon="right-to-bracket"
              @translatedLabel={{i18n (themePrefix "login_to_edit")}}
            />
          {{/if}}

          {{#if this.canViewHistory}}
            <DButton
              class="btn-default ark-wiki-toolbar__history"
              @action={{this.showHistory}}
              @icon="clock-rotate-left"
              @translatedLabel={{this.historyLabel}}
            />
          {{/if}}

          {{#if this.discussionHref}}
            <DButton
              class="btn-default ark-wiki-toolbar__discussion"
              @href={{this.discussionHref}}
              @icon="comments"
              @translatedLabel={{this.discussionLabel}}
            />
          {{/if}}
        </div>

        {{#if this.hintText}}
          <p class="ark-wiki-toolbar__hint">{{this.hintText}}</p>
        {{/if}}
      </div>
    {{/if}}
  </template>
}
