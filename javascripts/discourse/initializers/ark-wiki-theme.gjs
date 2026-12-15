import ArkWikiAnonymousToggle from "../components/ark-wiki-anonymous-toggle";
import Component from "@glimmer/component";
import { service } from "@ember/service";
import ArkWikiImageReview from "../components/ark-wiki-image-review";
import { installAnonymousPrivacy } from "../lib/anonymous-edit";
import { installAnonymousSave } from "../lib/anonymous-save";
import ArkWikiProfile from "../components/ark-wiki-profile";
import ArkWikiEntry from "../components/ark-wiki-entry";
import catalog from "../lib/catalog";
import { apiInitializer } from "discourse/lib/api";
import ArkWikiContributors from "../components/ark-wiki-contributors";
import ArkWikiToolbar from "../components/ark-wiki-toolbar";
import ArkWikiTopicUpdated from "../components/ark-wiki-topic-updated";
import {
  encyclopediaSlug,
  isEncyclopediaFirstPost,
  isEncyclopediaTopic,
} from "../lib/ark-wiki";

const DOCS_SIDEBAR = "discourse-docs-sidebar";

class DesktopToggle extends Component {
  @service site;
  <template>
    {{#unless this.site.mobileView}}
      <ArkWikiAnonymousToggle @outletArgs={{@outletArgs}} />
    {{/unless}}
  </template>
}

class MobileToggle extends Component {
  @service site;
  <template>
    {{#if this.site.mobileView}}
      <ArkWikiAnonymousToggle @outletArgs={{@outletArgs}} />
    {{/if}}
  </template>
}

// Documentation 只查目前及父路由的 category，巢狀首帖則放在 _nested.topic。
// 沿用原生側欄的切換、權限過濾及即時更新，僅補百科頁缺少的分類。
function supportNestedWikiSidebar(api) {
  const docs = api.container.lookup("service:doc-category-sidebar");
  if (!docs || Object.hasOwn(docs, "activeCategory")) {
    return;
  }
  const original = Object.getOwnPropertyDescriptor(
    Object.getPrototypeOf(docs),
    "activeCategory"
  )?.get;
  if (!original) {
    return;
  }
  Object.defineProperty(docs, "activeCategory", {
    configurable: true,
    get() {
      const current = original.call(this);
      if (current || this.router.currentRoute?.name !== "topic.fromParams") {
        return current;
      }
      const category = this.router.currentRoute.attributes?._nested?.topic?.category;
      return category?.slug === encyclopediaSlug() ? category : current;
    },
  });
}

function collapseDocsSidebarByDefault(api) {
  const sidebarState = api.container.lookup("service:sidebar-state");
  if (!sidebarState || sidebarState.isSectionCollapsed._arkWikiCollapsed) {
    return;
  }

  const original = sidebarState.isSectionCollapsed;
  sidebarState.isSectionCollapsed = function isSectionCollapsed(
    sectionKey,
    collapsedByDefault = false
  ) {
    if (typeof sectionKey === "string" && sectionKey.startsWith(DOCS_SIDEBAR)) {
      collapsedByDefault = true;
    }
    return original.call(this, sectionKey, collapsedByDefault);
  };
  sidebarState.isSectionCollapsed._arkWikiCollapsed = true;
}

export default apiInitializer((api) => {
  supportNestedWikiSidebar(api);
  collapseDocsSidebarByDefault(api);
  api.addTrackedPostProperties(
    "ark_wiki_contributors",
    "ark_wiki_monthly",
    "ark_wiki_meta",
    "ark_wiki_can_edit_anonymously"
  );
  installAnonymousSave(api);
  installAnonymousPrivacy(api);
  api.registerReviewableComponent("ReviewableArkWikiImage", () => ArkWikiImageReview);
  // 手機編輯時頂部會收起，選項跟隨底部儲存按鈕。
  api.renderInOutlet("before-composer-controls", DesktopToggle);
  api.renderInOutlet("composer-after-save-or-cancel", MobileToggle);
  api.renderInOutlet("below-user-summary-stats", ArkWikiProfile);
  api.renderBeforeWrapperOutlet("post-content-cooked-html", ArkWikiEntry);
  api.decorateCookedElement(catalog, { onlyStream: true, id: "ark-directory" });

  api.addPostClassesCallback((post) =>
    isEncyclopediaFirstPost(post) ? ["ark-wiki-entry"] : []
  );

  for (const name of ["topic-list-item-class", "latest-topic-list-item-class"]) {
    api.registerValueTransformer(name, ({ value, context }) =>
      isEncyclopediaTopic(context.topic) ? [...value, "ark-wiki-topic-item"] : value
    );
  }

  api.registerValueTransformer("topic-list-class", ({ value, context }) => {
    if (context?.category?.slug === encyclopediaSlug()) {
      return [...(value || []), "ark-wiki-topic-list"];
    }
    return value;
  });

  api.renderInOutlet("topic-list-after-title", ArkWikiTopicUpdated);

  api.renderBeforeWrapperOutlet("post-content-cooked-html", ArkWikiToolbar);
  api.renderAfterWrapperOutlet("post-content-cooked-html", ArkWikiContributors);
});
