import Component from "@glimmer/component";

export default class ArkWikiProfile extends Component {
  get model() {
    return this.args.outletArgs?.model ?? this.args.model;
  }

  get articles() {
    return this.model?.ark_wiki_articles ?? this.model?.user_summary?.ark_wiki_articles;
  }

  <template>
    {{#if this.articles.length}}
      <section class="ark-wiki-profile">
        <h3>參與的方舟百科條目</h3>
        <ul>
          {{#each this.articles as |article|}}
            <li>
              <small>{{#if article.created}}建立{{else}}編輯{{/if}}</small>
              <a href={{article.url}}>{{article.title}}</a>
            </li>
          {{/each}}
        </ul>
      </section>
    {{/if}}
  </template>
}
