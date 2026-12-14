import Component from "@glimmer/component";
import formatDate from "discourse/ui-kit/helpers/d-format-date";
import { i18n } from "discourse-i18n";
import { arkWikiMeta, isEncyclopediaTopic } from "../lib/ark-wiki";

export default class ArkWikiTopicUpdated extends Component {
  static shouldRender(outletArgs) {
    return isEncyclopediaTopic(
      outletArgs?.topic ?? outletArgs?.model ?? outletArgs
    );
  }

  get topic() {
    return this.args.outletArgs?.topic ?? this.args.topic ?? this.args.model;
  }

  get updatedAt() {
    return arkWikiMeta(this.topic).updated_at;
  }

  <template>
    {{#if this.updatedAt}}
      <span class="ark-wiki-topic-updated">
        {{formatDate this.updatedAt format="tiny" leaveAgo="true"}}
        {{i18n (themePrefix "updated_suffix")}}
      </span>
    {{/if}}
  </template>
}
