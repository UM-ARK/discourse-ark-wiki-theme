import Component from "@glimmer/component";
import ReviewableTopicLink from "discourse/components/reviewable/topic-link";

export default class ArkWikiImageReview extends Component {
  <template>
    <div class="ark-wiki-image-review">
      <strong>百科匿名修訂（含新圖片）</strong>
      <ReviewableTopicLink @reviewable={{@reviewable}} />
      {{#each @reviewable.ark_wiki_images as |url|}}
        <img src={{url}} alt="待審圖片" />
      {{/each}}
      <details>
        <summary>查看修訂後的完整正文</summary>
        <pre>{{@reviewable.payload.raw}}</pre>
      </details>
    </div>
  </template>
}
