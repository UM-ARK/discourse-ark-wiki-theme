import Component from "@glimmer/component";
import getURL from "discourse/lib/get-url";
import formatDate from "discourse/ui-kit/helpers/d-format-date";
import { i18n } from "discourse-i18n";
import {
  articleUpdatedAt,
  articleWikiMeta,
  isEncyclopediaFirstPost,
  parseWikiContributors,
} from "../lib/ark-wiki";

export default class ArkWikiContributors extends Component {
  static shouldRender(outletArgs) {
    return isEncyclopediaFirstPost(outletArgs?.post ?? outletArgs);
  }

  get post() {
    return this.args.outletArgs?.post ?? this.args.post;
  }

  get shouldShow() {
    return isEncyclopediaFirstPost(this.post);
  }

  get parsed() {
    return parseWikiContributors(
      this.post?.ark_wiki_contributors,
      this.post?.cooked,
      { showLegacyLinks: Boolean(settings.show_legacy_wiki_links) }
    );
  }

  get credits() {
    return this.post?.ark_wiki_contributors;
  }

  get people() {
    const { harbor, legacy } = this.parsed;
    return [
      ...harbor.map((person) => ({
        ...person,
        profileUrl:
          person.username && !person.anonymous
            ? getURL(`/u/${person.username}`)
            : null,
        source: "Harbor",
      })),
      ...legacy.map((person) => ({ ...person, source: "ARK Wiki" })),
    ];
  }

  get hasSource() {
    const source = this.parsed;
    return !!(
      source.oldid_url ||
      source.history_url ||
      source.first_edit ||
      source.updated ||
      source.license
    );
  }

  get hasSourceLinks() {
    return !!(this.parsed.oldid_url || this.parsed.history_url);
  }

  get showCard() {
    return this.people.length > 0 || this.hasSource || !!this.lastEditorUsername;
  }

  get sourceLabel() {
    if (this.parsed.revision_id) {
      return i18n(themePrefix("contributors.source_revision"), {
        id: this.parsed.revision_id,
      });
    }

    return this.hasSource ? i18n(themePrefix("contributors.source_name")) : null;
  }

  get lastEditorUsername() {
    return articleWikiMeta(this.post).last_editor_username;
  }

  get lastEditorIsAnonymous() {
    return this.lastEditorUsername?.toLowerCase() === "ark_wiki_anonymous";
  }

  get lastEditorLabel() {
    if (!this.lastEditorUsername) {
      return null;
    }

    return this.lastEditorIsAnonymous
      ? i18n(themePrefix("contributors.anonymous"))
      : this.lastEditorUsername;
  }

  get lastEditorUrl() {
    return this.lastEditorUsername && !this.lastEditorIsAnonymous
      ? getURL(`/u/${encodeURIComponent(this.lastEditorUsername)}`)
      : null;
  }

  get updatedAt() {
    return articleUpdatedAt(this.post);
  }

  <template>
    {{#if this.shouldShow}}
      {{#if this.credits.accepted.length}}
        <div class="ark-participation">
          <strong>已採納建議</strong>
          {{#each this.credits.accepted as |reply|}}
            <a href={{reply.url}}>{{reply.username}} · #{{reply.number}}</a>
          {{/each}}
        </div>
      {{/if}}
      {{#if this.showCard}}
        <section class="ark-wiki-contributors" aria-labelledby="ark-wiki-contributors-title">
          <h3 id="ark-wiki-contributors-title" class="ark-wiki-contributors__title">
            {{i18n (themePrefix "contributors.title")}}
          </h3>
          {{#if this.people.length}}
            <ul class="ark-wiki-contributors__list">
              {{#each this.people as |person|}}
                <li class="ark-wiki-contributors__item" title={{person.source}}>
                  {{#if person.avatar}}
                    <img class="ark-wiki-avatar" src={{person.avatar}} width="32" height="32" loading="lazy" alt="" />
                  {{else}}
                    <span class="ark-wiki-avatar" data-tone={{person.tone}} aria-hidden="true">{{person.initial}}</span>
                  {{/if}}
                  {{#if person.profileUrl}}
                    <a class="ark-wiki-contributors__user" href={{person.profileUrl}}>{{person.name}}</a>
                  {{else}}
                    <span class="ark-wiki-contributors__name">{{person.name}}</span>
                  {{/if}}
                  <span class="ark-wiki-contributors__count">
                    {{i18n (themePrefix "contributors.count") count=person.count}}
                  </span>
                </li>
              {{/each}}
            </ul>
          {{/if}}
          {{#if this.lastEditorUsername}}
            <p class="ark-wiki-contributors__last-edit">
              {{i18n (themePrefix "contributors.last_edited_prefix")}}
              {{#if this.lastEditorIsAnonymous}}
                <span class="ark-wiki-contributors__name">
                  {{this.lastEditorLabel}}
                </span>
              {{else}}
                <a class="ark-wiki-contributors__user" href={{this.lastEditorUrl}}>
                  {{this.lastEditorLabel}}
                </a>
              {{/if}}
              {{#if this.updatedAt}}
                {{i18n (themePrefix "contributors.last_edited_middle")}}
                {{formatDate this.updatedAt format="medium" leaveAgo="true"}}
              {{/if}}
              {{i18n (themePrefix "contributors.last_edited_suffix")}}
            </p>
          {{/if}}
          {{#if this.hasSource}}
            <details class="ark-wiki-sources">
              <summary>{{i18n (themePrefix "contributors.sources")}}</summary>
              <dl class="ark-wiki-sources__meta">
                {{#if this.sourceLabel}}
                  <dt>{{i18n (themePrefix "contributors.source_label")}}</dt>
                  <dd>
                    {{#if this.parsed.oldid_url}}
                      <a href={{this.parsed.oldid_url}}>{{this.sourceLabel}}</a>
                    {{else}}
                      {{this.sourceLabel}}
                    {{/if}}
                  </dd>
                {{/if}}
                {{#if this.parsed.first_edit}}
                  <dt>{{i18n (themePrefix "contributors.first_edit")}}</dt>
                  <dd>{{this.parsed.first_edit}}</dd>
                {{/if}}
                {{#if this.parsed.updated}}
                  <dt>{{i18n (themePrefix "contributors.original_updated")}}</dt>
                  <dd>{{this.parsed.updated}}</dd>
                {{/if}}
                {{#if this.parsed.license}}
                  <dt>{{i18n (themePrefix "contributors.license_label")}}</dt>
                  <dd>
                    {{#if this.parsed.license_url}}
                      <a href={{this.parsed.license_url}}>{{this.parsed.license}}</a>
                    {{else}}
                      {{this.parsed.license}}
                    {{/if}}
                  </dd>
                {{/if}}
              </dl>
              {{#if this.hasSourceLinks}}
                <p class="ark-wiki-sources__links">
                  {{#if this.parsed.oldid_url}}
                    <a href={{this.parsed.oldid_url}}>{{i18n (themePrefix "contributors.view_original")}}</a>
                  {{/if}}
                  {{#if this.parsed.history_url}}
                    <a href={{this.parsed.history_url}}>{{i18n (themePrefix "contributors.view_revisions")}}</a>
                  {{/if}}
                </p>
              {{/if}}
              {{#if this.parsed.legacy.length}}
                <p class="ark-wiki-sources__note">{{i18n (themePrefix "contributors.note")}}</p>
              {{/if}}
            </details>
          {{/if}}
        </section>
      {{/if}}
    {{/if}}
  </template>
}
