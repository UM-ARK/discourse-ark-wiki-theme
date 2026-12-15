import Category from "discourse/models/category";
import { getOwnerWithFallback } from "discourse/lib/get-owner";
import dates from "./course-dates";
import {
  consumeIndexFilter,
  encyclopediaCategory,
  entryTopicId,
  isEncyclopediaFirstPost,
} from "./ark-wiki";

function node(tag, cls, text) {
  const el = document.createElement(tag);
  if (cls) {
    el.className = cls;
  }
  if (text) {
    el.textContent = text;
  }
  return el;
}

function link(item, label = item.title) {
  const a = node("a", "", label);
  a.href = item.href;
  return a;
}

function courseTable(items) {
  const table = node("table", "ark-courses");
  const head = table.createTHead().insertRow();
  for (const title of ["課程編號", "課程名稱", "舊站更新"]) {
    const th = node("th", "", title);
    th.scope = "col";
    head.append(th);
  }
  const body = table.createTBody();
  for (const item of items) {
    const row = body.insertRow();
    const match = item.title.match(/^((?:[A-Z]{4}\d{4}\s*)+)(.*)$/);
    row.insertCell().append(link(item, match?.[1].trim() || "—"));
    row.insertCell().append(link(item, match?.[2].trim() || item.title));
    row.insertCell().textContent = dates[item.title] || "—";
  }
  return table;
}

export default function catalog(element, helper) {
  const post = helper?.model;
  if (!isEncyclopediaFirstPost(post) ||
      Number(post.topic_id ?? post.topic?.id) !== Number(settings.encyclopedia_index_topic_id)) {
    return;
  }
  const category = encyclopediaCategory(post);
  // Documentation 可能將分類介紹帖自動放進「待分類」。
  const aboutId = entryTopicId({ href: category?.topic_url });
  const groups = [];
  function addSection(section, parent = "") {
    const name = [parent, section.text].filter(Boolean).join(" / ") || "其他條目";
    const items = [];
    for (const entry of section.items ?? section.links ?? []) {
      if (entry.type === "section") {
        addSection(entry, name);
        continue;
      }
      if (!entry.href || !entry.text) {
        continue;
      }
      let url;
      try {
        url = new URL(entry.href, window.location.href);
      } catch {
        continue;
      }
      if (!url || url.origin !== location.origin || !url.pathname.startsWith("/t/")) {
        continue;
      }
      const id = entryTopicId(entry);
      if (id !== Number(settings.encyclopedia_index_topic_id) && (!aboutId || id !== aboutId)) {
        items.push({ title: entry.text, href: url.href });
      }
    }
    if (items.length) {
      groups.push({ name, items, course: name.endsWith("課程") });
    }
  }
  // The same visibility-filtered sections power Doc Categories and this page.
  if (!Array.isArray(category?.doc_category_index)) {
    return;
  }
  function update(sections) {
    groups.length = 0;
    for (const section of sections ?? []) {
      addSection(section);
    }
    render();
  }
  const home = node("div", "ark-directory");
  const search = node("input", "ark-search");
  search.type = "search";
  search.placeholder = "搜尋條目、課程編號或分類";
  search.setAttribute("aria-label", search.placeholder);
  const status = node("span", "ark-total");
  status.setAttribute("role", "status");
  const bar = node("div", "ark-searchbar");
  bar.append(search, status);
  const tabs = node("div", "ark-filters");
  const grid = node("div", "ark-sections");
  home.append(bar, tabs, grid);
  let mode = 0;
  const buttons = ["全部", "主題分類", "課程"].map((label, i) => {
    const button = node("button", "", label);
    button.type = "button";
    button.onclick = () => {
      mode = i;
      render();
    };
    tabs.append(button);
    return button;
  });
  function render() {
    const words = search.value.trim().toLowerCase().split(/\s+/);
    buttons.forEach((b, i) => b.setAttribute("aria-pressed", String(i === mode)));
    grid.replaceChildren();
    let total = 0;
    for (const group of groups) {
      if (mode && group.course !== (mode === 2)) {
        continue;
      }
      const items = group.items.filter((item) =>
        words.every((word) => (group.name + " " + item.title).toLowerCase().includes(word))
      );
      if (!items.length) {
        continue;
      }
      total += items.length;
      const section = node("section", group.course ? "ark-course" : "ark-subject");
      const heading = node("div", "ark-group-name", group.name);
      heading.setAttribute("role", "heading");
      heading.setAttribute("aria-level", "2");
      heading.append(node("small", "", String(items.length)));
      section.append(heading);
      if (group.course) {
        section.append(courseTable(items));
      } else {
        const links = node("div", "ark-links");
        for (const item of items) {
          links.append(link(item));
        }
        section.append(links);
      }
      grid.append(section);
    }
    status.textContent = total + " 篇";
    if (!total) {
      grid.append(node("p", "ark-empty", "找不到符合的條目，請換個關鍵字或切回「全部」。"));
    }
  }
  search.addEventListener("input", render);
  // 由麵包屑點擊分區跳回目錄時，直接套用該分區的關鍵字。
  const requested = new URLSearchParams(window.location.search).get("q");
  const pending = consumeIndexFilter();
  const initialQuery = (requested || pending || "").trim();
  if (initialQuery) {
    search.value = initialQuery;
  }
  update(category.doc_category_index);
  const owner = getOwnerWithFallback();
  const bus = owner.lookup("service:message-bus");
  const sidebar = owner.lookup("service:doc-category-sidebar");
  let generation = 0;
  const changed = (data) => {
    const entry = data?.categories?.find((c) => c.id === category.id);
    if (data?.deleted_categories?.includes(category.id)) {
      generation++;
      update([]);
    } else if (entry?.doc_category_index !== undefined) {
      generation++;
      update(entry.doc_category_index);
    }
  };
  // Reconcile on entry and after a background tab misses a broadcast.
  const refresh = async () => {
    if (document.hidden) {
      return;
    }
    const request = ++generation;
    try {
      const result = await Category.reloadById(category.id);
      if (generation !== request) {
        return;
      }
      const sections = result.category.doc_category_index ?? [];
      update(sections);
      sidebar?.maybeUpdateIndexContent({
        categories: [{ id: category.id, doc_category_index: sections }],
      });
    } catch (error) {
      if (generation === request && [403, 404].includes(error?.status)) {
        update([]);
      }
    }
  };
  bus.subscribe("/categories", changed);
  document.addEventListener("visibilitychange", refresh);
  refresh();
  // Discourse adopts only the detached cooked element after decoration.
  const source = node("div", "ark-index-source");
  source.append(...element.childNodes);
  element.append(home, source);
  return () => {
    generation++;
    bus.unsubscribe("/categories", changed);
    document.removeEventListener("visibilitychange", refresh);
    home.remove();
    source.replaceWith(...source.childNodes);
  };
}
