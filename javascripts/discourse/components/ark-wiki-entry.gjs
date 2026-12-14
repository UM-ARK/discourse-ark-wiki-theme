import Component from "@glimmer/component";
import { service } from "@ember/service";
import Category from "discourse/models/category";
import { encyclopediaSlug } from "../lib/ark-wiki";

export default class ArkWikiEntry extends Component {
  @service currentUser;

  get post() {
    return this.args.outletArgs?.post ?? this.args.post;
  }

  get index() {
    return this.post?.post_number === 1 &&
      Number(this.post.topic?.id) === Number(settings.encyclopedia_index_topic_id) &&
      this.post.topic?.category?.slug === encyclopediaSlug();
  }

  get needsReview() {
    return !this.currentUser?.staff && this.currentUser?.trust_level === 1;
  }

  get composeUrl() {
    const post = this.post;
    if (!this.currentUser || post?.post_number !== 1) {
      return null;
    }
    const category = Category.findBySlug(encyclopediaSlug());
    if (!category?.canCreateTopic || (!this.currentUser.staff && this.currentUser.trust_level < 1)) {
      return null;
    }
    const query = new URLSearchParams({ category_id: category.id });
    if (!this.index) {
      const topic = post.topic;
      if (topic?.archetype !== "regular" || !topic.visible || post.hidden ||
          topic.category?.read_restricted !== false || topic.category.id === category.id) {
        return null;
      }
      query.set("body", "\n\n參考討論：" + window.location.origin + "/t/" + topic.id);
    }
    return "/new-topic?" + query.toString();
  }

  get monthly() {
    return this.post?.ark_wiki_monthly?.map((row) => ({
      ...row, url: "/u/" + encodeURIComponent(row.username) + "/summary",
    }));
  }

  get showIndexBar() {
    return this.index && !!(this.composeUrl || this.monthly?.length);
  }

  <template>
    {{#if this.showIndexBar}}
      <div class="ark-wiki-index-bar">
        {{#if this.composeUrl}}
          <a class="btn btn-primary" href={{this.composeUrl}}>
            {{#if this.needsReview}}投稿百科（需審核）{{else}}建立百科條目{{/if}}
          </a>
        {{/if}}
        {{#if this.monthly.length}}
          <div class="ark-wiki-index-bar__monthly">
            <strong>本月貢獻 Wiki</strong>
            {{#each this.monthly as |row|}}
              <a href={{row.url}}>{{row.username}} · {{row.articles}} 篇</a>
            {{/each}}
          </div>
        {{/if}}
      </div>
    {{else if this.composeUrl}}
      <a class="btn btn-flat ark-to-wiki" href={{this.composeUrl}}>
        整理成百科{{#if this.needsReview}}（需審核）{{/if}}
      </a>
    {{/if}}
  </template>
}
