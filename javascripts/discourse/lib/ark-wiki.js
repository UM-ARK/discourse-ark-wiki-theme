import { get } from "@ember/object";
import Category from "discourse/models/category";

const DEFAULT_SLUG = "ark-encyclopedia";
const WIKI_ORIGIN = "https://wiki.umall.one";
const GFDL_LABEL = "GFDL 1.3+";
const GFDL_URL = "https://www.gnu.org/licenses/fdl-1.3.html";

// 站內跳轉會清洗未宣告的 query param，分區篩選先暫存在模組內。
let pendingIndexFilter = null;

export function encyclopediaSlug() {
  const slug = settings?.encyclopedia_category_slug;
  return typeof slug === "string" && slug.trim() ? slug.trim() : DEFAULT_SLUG;
}

export function encyclopediaIndexTopicId() {
  const id = Number.parseInt(settings?.encyclopedia_index_topic_id, 10);
  return Number.isInteger(id) && id > 0 ? id : null;
}

export function requestIndexFilter(name) {
  pendingIndexFilter = stringOrNull(name);
}

export function consumeIndexFilter() {
  const name = pendingIndexFilter;
  pendingIndexFilter = null;
  return name;
}

export function encyclopediaCategory(post) {
  const topic = post?.topic;
  if (!topic) {
    return null;
  }

  return topic.category || Category.findById(topic.category_id);
}

export function isEncyclopediaTopic(topic) {
  return encyclopediaCategory({ topic })?.slug === encyclopediaSlug();
}

export function isEncyclopediaFirstPost(post) {
  if (!post || post.post_number !== 1) {
    return false;
  }

  return encyclopediaCategory(post)?.slug === encyclopediaSlug();
}

// 反查條目在目錄中的分區，路徑與 catalog.js 一樣以「 / 」串接。
export function findIndexSection(category, topicId) {
  const id = Number(topicId);
  if (!Number.isInteger(id) || id <= 0) {
    return null;
  }

  const sections = category && get(category, "doc_category_index");
  return Array.isArray(sections) ? findSection(sections, id, "") : null;
}

function findSection(sections, topicId, parent) {
  for (const section of sections) {
    const name = [parent, section?.text].filter(Boolean).join(" / ") || "其他條目";

    for (const entry of sectionEntries(section)) {
      if (entry?.type === "section") {
        const found = findSection([entry], topicId, name);
        if (found) {
          return found;
        }
        continue;
      }

      if (entryTopicId(entry) === topicId) {
        return { id: section.id, name };
      }
    }
  }

  return null;
}

// 文件分區的子項可能是 items（含巢狀分區）或 links（純連結）。
function sectionEntries(section) {
  if (Array.isArray(section?.items)) {
    return section.items;
  }

  return Array.isArray(section?.links) ? section.links : [];
}

export function entryTopicId(entry) {
  const direct = Number.parseInt(entry?.topic_id, 10);
  if (Number.isInteger(direct) && direct > 0) {
    return direct;
  }

  const match = String(entry?.href ?? "").match(/\/t\/(?:[^/]+\/)?(\d+)/);
  return match ? Number.parseInt(match[1], 10) : null;
}

export function arkWikiMeta(object) {
  const raw = read(object, "ark_wiki_meta");
  if (!raw || typeof raw !== "object") {
    return { updated_at: null, last_editor_username: null };
  }

  return {
    updated_at: parseIsoDate(read(raw, "updated_at")),
    last_editor_username: stringOrNull(read(raw, "last_editor_username")),
  };
}

export function articleWikiMeta(post) {
  // A null editor on the current revision must not revive an older name.
  return read(post, "ark_wiki_meta")
    ? arkWikiMeta(post)
    : arkWikiMeta(read(post, "topic"));
}

export function articleUpdatedAt(post) {
  return articleWikiMeta(post).updated_at;
}

export function contributorCount(post) {
  const parsed = parseWikiContributors(
    read(post, "ark_wiki_contributors"),
    read(post, "cooked")
  );
  // Anonymous legacy edits are grouped and do not identify one person.
  return [...parsed.legacy, ...parsed.harbor].filter((person) => !person.anonymous).length;
}

export function parseWikiContributors(raw, cooked, { showLegacyLinks = true } = {}) {
  let data = raw;

  if (typeof data === "string") {
    try {
      data = JSON.parse(data);
    } catch {
      data = null;
    }
  }

  if (!data || typeof data !== "object") {
    return emptyCredits();
  }

  const source = read(data, "source");
  const pageId = idOrNull(read(data, "page_id") ?? read(source, "page_id"));
  const revisionId = idOrNull(read(data, "revision_id") ?? read(source, "revision_id"));
  // 舊站關停後不再輸出外連，但版本、日期、授權與署名照舊顯示。
  const oldidUrl = showLegacyLinks
    ? wikiUrl(read(source, "oldid_url") ?? read(data, "oldid_url")) ||
      (revisionId ? `${WIKI_ORIGIN}/index.php?oldid=${revisionId}` : null)
    : null;
  const historyUrl = showLegacyLinks
    ? wikiUrl(read(source, "history_url") ?? read(data, "history_url")) ||
      (pageId ? `${WIKI_ORIGIN}/index.php?curid=${pageId}&action=history` : null)
    : null;
  const hasWiki = !!(
    pageId ||
    revisionId ||
    oldidUrl ||
    historyUrl ||
    read(source, "site") === "ARK Wiki"
  );
  const cookedDates = parseCookedDates(cooked);
  const legacy = normalizePeople(read(data, "legacy"));
  const harbor = mergeCreator(
    normalizePeople(read(data, "harbor")),
    read(data, "creator"),
    hasWiki || legacy.length > 0 || !!read(data, "source")
  );

  return {
    legacy,
    harbor,
    page_id: pageId,
    revision_id: revisionId,
    first_edit:
      dateOrNull(read(source, "first_edit_utc") ?? read(data, "first_edit_utc")) ||
      cookedDates.first_edit ||
      null,
    updated:
      dateOrNull(read(source, "updated_utc") ?? read(data, "updated_utc")) ||
      cookedDates.updated ||
      null,
    oldid_url: oldidUrl,
    history_url: historyUrl,
    license: stringOrNull(read(source, "license") ?? read(data, "license")) ||
      (hasWiki ? GFDL_LABEL : null),
    license_url:
      licenseUrl(read(source, "license_url") ?? read(data, "license_url")) ||
      (hasWiki ? GFDL_URL : null),
  };
}

function emptyCredits() {
  return {
    legacy: [],
    harbor: [],
    page_id: null,
    revision_id: null,
    first_edit: null,
    updated: null,
    oldid_url: null,
    history_url: null,
    license: null,
    license_url: null,
  };
}

function normalizePeople(list) {
  if (!Array.isArray(list)) {
    return [];
  }

  return list
    .map((item, index) => {
      const row = item && typeof item === "object" ? item : {};
      const name = stringOrNull(row.name);
      const rawUsername = stringOrNull(row.username);
      const anonymous =
        row.anonymous === true ||
        rawUsername?.toLowerCase() === "ark_wiki_anonymous";
      const username = anonymous ? null : rawUsername;
      const count = Number.parseInt(row.count, 10);
      const displayName =
        anonymous && (!name || name.toLowerCase() === "ark_wiki_anonymous")
          ? "匿名編輯者"
          : name || username;

      if (!displayName) {
        return null;
      }

      return {
        avatar: username && row.avatar_template
          ? row.avatar_template.replace("{size}", "64")
          : null,
        anonymous,
        initial: anonymous ? "匿" : Array.from(displayName)[0].toUpperCase(),
        tone: anonymous ? "anon" : displayName.codePointAt(0) % 5,
        key: `${username || displayName}-${index}`,
        name: displayName,
        username,
        count: Number.isFinite(count) && count > 0 ? count : 1,
      };
    })
    .filter(Boolean);
}

// 原創首帖計一次。舊站署名獨立保留，不把匯入者當作原作者。
function mergeCreator(people, creator, migrated) {
  const username = migrated ? null : stringOrNull(creator);
  if (!username) {
    return people;
  }

  // normalizePeople 已建立新物件，不會修改 API 的原始資料。
  const lower = username.toLowerCase();
  const author = people.find((person) => person.username?.toLowerCase() === lower);
  if (author) {
    author.count++;
  } else {
    people.unshift(...normalizePeople([{ username, count: 1 }]));
  }

  // 同次數時先列建立者，其餘沿用後端排序。
  return people.sort((a, b) =>
    b.count - a.count ||
    Number(b.username?.toLowerCase() === lower) - Number(a.username?.toLowerCase() === lower)
  );
}

function parseCookedDates(cooked) {
  if (!cooked) {
    return {};
  }

  const text = String(cooked).replace(/<[^>]+>/g, " ");
  const match = text.match(
    /最早公開編輯\s+(\d{4}-\d{2}-\d{2}).{0,40}本版\s+(\d{4}-\d{2}-\d{2})/
  );

  if (!match) {
    return {};
  }

  return { first_edit: match[1], updated: match[2] };
}

function read(object, key) {
  if (object == null || typeof object !== "object") {
    return undefined;
  }

  return typeof object.get === "function" ? object.get(key) : object[key];
}

function idOrNull(value) {
  const text = stringOrNull(value);
  return text && /^\d+$/.test(text) ? text : null;
}

function dateOrNull(value) {
  const text = stringOrNull(value);
  const match = text && text.match(/^(\d{4}-\d{2}-\d{2})/);
  return match ? match[1] : null;
}

function parseIsoDate(value) {
  const text = stringOrNull(value);
  if (!text) {
    return null;
  }

  const date = new Date(text);
  return Number.isNaN(date.getTime()) ? null : date;
}

function wikiUrl(value) {
  return allowedUrl(value, (url) => url.hostname === "wiki.umall.one");
}

function licenseUrl(value) {
  return allowedUrl(
    value,
    (url) => url.hostname === "www.gnu.org" && url.pathname.startsWith("/licenses/")
  );
}

function allowedUrl(value, matches) {
  const text = stringOrNull(value);
  if (!text) {
    return null;
  }

  try {
    const url = new URL(text);
    if (url.protocol === "https:" && matches(url)) {
      return url.toString();
    }
  } catch {
    return null;
  }

  return null;
}

function stringOrNull(value) {
  if (value == null) {
    return null;
  }

  const text = String(value).trim();
  return text.length ? text : null;
}
