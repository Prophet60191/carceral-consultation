// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html";
// Establish Phoenix Socket and LiveView configuration.
import { Socket, Presence } from "phoenix";
import { LiveSocket } from "phoenix_live_view";
import topbar from "../vendor/topbar";
import { themeColor, initThemeSwitcher } from "./theme.js";
initThemeSwitcher();
import moment from "moment-timezone";
import "moment/locale/de";
import "moment/locale/fr";
import "moment/locale/es";
import "moment/locale/nl";
import "moment/locale/it";
import "moment/locale/hu";
import "moment/locale/lv";
import "moment/locale/ja";
import QRCodeStyling from "qr-code-styling";
import { Presenter } from "./presenter";
import { Manager } from "./manager";
import { AudioCapture } from "./audio_capture";
import DateTimeLocal from "./date_time_local.mjs";
import Split from "split-grid";
import CustomHooks from "./hooks";
import { installAlertDialog } from "./alert_dialog";
import { installToaster } from "./toaster";
import { installLanding } from "./landing";
import { installPasswordReveal } from "./password_reveal";
import { installTooltips } from "./tooltip";
import { Messenger } from "./messenger";
import { PdfViewer } from "./pdf_viewer";
import { ManagePages } from "./manage_pages";
import { PostLongPress } from "./post_long_press";
import { Combobox } from "./combobox";
import { HelpPanel, HelpPage } from "./help_panel";
import "./admin-charts.js";

// Get supported locales from backend configuration or fallback to default list
const supportedLocales = (() => {
  try {
    return JSON.parse(
      document.querySelector('meta[name="supported-locales"]')?.content ||
        "null",
    );
  } catch (e) {
    return null;
  }
})() || ["en", "fr", "de", "es", "nl", "it", "hu", "lv", "ja"];

var locale =
  document.querySelector("html").getAttribute("lang") ||
  navigator.language.split("-")[0];

if (!supportedLocales.includes(locale)) {
  locale = "en";
}

moment.locale("en");
moment.locale(locale);

let csrfToken = document
  .querySelector("meta[name='csrf-token']")
  .getAttribute("content");
let Hooks = {};
// The participant's messenger, intro page and live room (assets/js/messenger.js)
Hooks.Messenger = Messenger;
// The handout viewer (assets/js/pdf_viewer.js, docs/MATERIALS.md)
Hooks.PdfViewer = PdfViewer;
// The manage screen's swipeable cards on phones and tablets (assets/js/manage_pages.js)
Hooks.ManagePages = ManagePages;
// Staff messages: long press for the actions on touch screens (assets/js/post_long_press.js)
Hooks.PostLongPress = PostLongPress;
// The "Add" combobox (assets/js/combobox.js, ClaperWeb.Component.Combobox)
Hooks.Combobox = Combobox;
// Contextual Help drawer and full /help handbook (assets/js/help_panel.js, docs/HELP.md)
Hooks.HelpPanel = HelpPanel;
Hooks.HelpPage = HelpPage;
// Format UTC server timestamps in the viewer's timezone after LiveView mounts.
Hooks.LocalDate = {
  mounted() {
    this.formatDate();
  },
  updated() {
    this.formatDate();
  },
  formatDate() {
    const value = moment
      .utc(this.el.dataset.utc)
      .local()
      .format(this.el.dataset.format);
    this.el.textContent =
      this.el.dataset.capitalize === "true"
        ? value.charAt(0).toUpperCase() + value.slice(1)
        : value;
  },
};

Hooks.EmbeddedBanner = {
  mounted() {
    if (window !== window.parent) {
      this.el.classList.remove("hidden");
    }
  },
  updated() {
    if (window !== window.parent) {
      this.el.classList.remove("hidden");
    }
  },
};

Hooks.Split = {
  mounted() {
    const type = this.el.dataset.type;
    const id = this.el.id;
    const gutter = this.el.dataset.gutter;
    const forceLayout = this.el.classList.contains("grid-cols-[1fr]");
    const columnSlitValue =
      localStorage.getItem(`column-split-${id}`) || "1fr 10px 1fr";
    const rowSlitValue =
      localStorage.getItem(`row-split-${id}`) || "0.5fr 10px 1fr";

    if (type === "column") {
      this.columnSplit = Split({
        columnGutters: [
          {
            track: 1,
            element: this.el.querySelector(gutter),
          },
        ],
        onDragEnd: () => {
          const currentPosition = this.el.style["grid-template-columns"];
          localStorage.setItem(`column-split-${id}`, currentPosition);
        },
      });
      if (!forceLayout) {
        this.el.style["grid-template-columns"] = columnSlitValue;
      }
    } else {
      this.rowSplit = Split({
        rowGutters: [
          {
            track: 1,
            element: this.el.querySelector(gutter),
          },
        ],
        onDragEnd: () => {
          const value = this.el.style["grid-template-rows"];
          localStorage.setItem(`row-split-${id}`, value);
        },
      });
      if (!forceLayout) {
        this.el.style["grid-template-rows"] = rowSlitValue;
      }
    }
  },
  updated() {
    const id = this.el.id;
    const forceLayout = this.el.classList.contains("grid-cols-[1fr]");
    if (forceLayout) {
      return;
    }

    if (this.columnSplit) {
      this.columnSplit.destroy();
    }
    if (this.rowSplit) {
      this.rowSplit.destroy();
    }

    this.mounted();
  },
  destroyed() {
    if (this.columnSplit) {
      this.columnSplit.destroy();
    }
    if (this.rowSplit) {
      this.rowSplit.destroy();
    }
  },
};

Hooks.Scroll = {
  mounted() {
    if (this.el.dataset.postsNb > 4)
      window.scrollTo({
        top: document.querySelector(this.el.dataset.target).scrollHeight,
        behavior: "smooth",
      });
    this.handleEvent("scroll", () => {});
  },
  updated() {
    let t = document.querySelector(this.el.dataset.target);
    if (
      this.el.childElementCount > 4 &&
      window.scrollY + window.innerHeight >= t.offsetHeight - 300
    ) {
      window.scrollTo({ top: t.scrollHeight, behavior: "smooth" });
    }
  },
};

// A list of messages in chat order (newest at the bottom): it opens at the
// newest, follows new messages while you're at the bottom, and otherwise
// counts them on a "new messages" pill. Participants' feed and the staff
// lists (manage screen, Jose 2026-11-16). data-item-prefix: the stream's
// item ids ("posts-" by default); data-follow="false": a list sorted some
// other way (questions by likes), which stays at the top.
Hooks.RoomFeed = {
  follows() {
    return this.el.dataset.follow !== "false";
  },
  mounted() {
    this.chip = document.querySelector(this.el.dataset.chip);
    this.following = this.follows();
    this.unread = 0;
    this.atBottom = true;
    this.onScroll = () => {
      this.atBottom = this.distanceFromBottom() <= 48;
      if (this.atBottom) this.clearUnread();
    };
    this.onChipClick = () => this.scrollToBottom(true);
    this.onMessageSent = () => {
      this.sentMessage = true;
      this.scrollToBottom(true);
      clearTimeout(this.sentMessageTimeout);
      this.sentMessageTimeout = setTimeout(() => {
        this.sentMessage = false;
      }, 1000);
    };
    this.el.addEventListener("scroll", this.onScroll, { passive: true });
    this.el.addEventListener("room:message-sent", this.onMessageSent);
    this.chip?.addEventListener("click", this.onChipClick);
    if (this.following) requestAnimationFrame(() => this.scrollToBottom(true));
  },
  beforeUpdate() {
    this.wasAtBottom = this.distanceFromBottom() <= 48;
    this.previousPostCount = this.postCount();
  },
  updated() {
    // Re-sorted (questions by date / by likes): to the newest, or the top
    if (this.follows() !== this.following) {
      this.following = this.follows();
      if (this.following)
        requestAnimationFrame(() => this.scrollToBottom(true));
      else this.el.scrollTo({ top: 0 });
      return;
    }
    if (!this.following) return;

    const newPostCount = this.postCount();
    const hasNewPost = newPostCount > this.previousPostCount;

    if (hasNewPost && this.sentMessage) {
      clearTimeout(this.sentMessageTimeout);
      this.sentMessage = false;
      requestAnimationFrame(() => this.scrollToBottom(true));
    } else if (hasNewPost && this.wasAtBottom) {
      this.scrollToBottom();
    } else if (hasNewPost) {
      this.unread += newPostCount - this.previousPostCount;
      this.showUnread();
    }
  },
  destroyed() {
    this.el.removeEventListener("scroll", this.onScroll);
    this.el.removeEventListener("room:message-sent", this.onMessageSent);
    this.chip?.removeEventListener("click", this.onChipClick);
    clearTimeout(this.sentMessageTimeout);
  },
  postCount() {
    const prefix = this.el.dataset.itemPrefix || "posts-";
    return this.el.querySelectorAll(`:scope > [id^='${prefix}']`).length;
  },
  distanceFromBottom() {
    return this.el.scrollHeight - this.el.scrollTop - this.el.clientHeight;
  },
  scrollToBottom(instant = false) {
    this.el.scrollTo({
      top: this.el.scrollHeight,
      behavior: instant ? "auto" : "smooth",
    });
    this.atBottom = true;
    this.clearUnread();
  },
  showUnread() {
    if (!this.chip) return;
    const count = this.chip.querySelector("[data-unread-count]");
    if (count) count.textContent = this.unread;
    this.chip.classList.remove("hidden");
  },
  clearUnread() {
    this.unread = 0;
    this.chip?.classList.add("hidden");
  },
};

Hooks.ScrollIntoDiv = {
  mounted() {
    let useParent = this.el.dataset.useParent === "true";
    this.scrollElement =
      this.el.dataset.useParent === "true" ? this.el.parentElement : this.el;
    this.checkIfAtBottom();
    this.scrollToBottom(true);
    this.handleEvent("scroll", () => this.scrollToBottom());
    this.scrollElement.addEventListener("scroll", () => this.checkIfAtBottom());
  },
  checkIfAtBottom() {
    this.isAtBottom =
      this.scrollElement.scrollHeight -
        this.scrollElement.scrollTop -
        this.scrollElement.clientHeight <=
      30;
  },
  scrollToBottom(force = false) {
    if (force || this.isAtBottom) {
      this.scrollElement.scrollTo({
        top: this.scrollElement.scrollHeight,
        behavior: "smooth",
      });
    }
  },
  updated() {
    this.scrollToBottom();
  },
  destroyed() {
    this.scrollElement.removeEventListener("scroll", () =>
      this.checkIfAtBottom(),
    );
  },
};

Hooks.NicknamePicker = {
  mounted() {
    this.storageKey = this.el.dataset.storageKey || "nickname";
    this.onClick = (event) => this.clicked(event);
    let currentNickname = this.currentNickname();
    if (currentNickname.length > 0) {
      this.pushEvent("set-nickname", { nickname: currentNickname });
    }

    this.el.addEventListener("click", this.onClick);
  },
  reconnected() {
    let currentNickname = this.currentNickname();
    if (currentNickname.length > 0) {
      this.pushEvent("set-nickname", { nickname: currentNickname });
    }
  },
  destroyed() {
    this.el.removeEventListener("click", this.onClick);
  },
  clicked(e) {
    let nickname = prompt(
      this.el.dataset.prompt,
      localStorage.getItem(this.storageKey) || "",
    );

    if (nickname) {
      nickname = nickname.trim();
      if (nickname.length < 2 || nickname.length > 20) {
        window.alert(this.el.dataset.invalid);
        return;
      }
      localStorage.setItem(this.storageKey, nickname);
      this.pushEvent("set-nickname", { nickname });
      this.js().exec(this.el.dataset.close);
    }
  },
  currentNickname() {
    const scopedNickname = localStorage.getItem(this.storageKey);
    if (scopedNickname !== null) return scopedNickname;

    const legacyNickname = (localStorage.getItem("nickname") || "").trim();
    localStorage.removeItem("nickname");
    if (legacyNickname.length < 2 || legacyNickname.length > 20) return "";

    localStorage.setItem(this.storageKey, legacyNickname);
    return legacyNickname;
  },
};

Hooks.EmptyNickname = {
  mounted() {
    this.onClick = () => {
      localStorage.removeItem(this.el.dataset.storageKey || "nickname");
      localStorage.removeItem("nickname");
    };
    this.el.addEventListener("click", this.onClick);
  },
  destroyed() {
    this.el.removeEventListener("click", this.onClick);
  },
};

Hooks.SearchableSelect = {
  mounted() {
    this.handleEvent("update_hidden_field", (payload) => {
      if (payload.id === this.el.id) {
        this.el.value = payload.value;
        // Trigger a change event to update the form
        const event = new Event("input", { bubbles: true });
        this.el.dispatchEvent(event);
      }
    });
  },
};

Hooks.PostForm = {
  mounted() {
    this.storageKey = this.el.dataset.storageKey;
    this.bindElements();
    this.restoreDraft();
    this.handleEvent("post-saved", () => {
      this.ta.value = "";
      localStorage.removeItem(this.storageKey);
      this.updateState();
      document
        .querySelector("#chat-feed")
        ?.dispatchEvent(new CustomEvent("room:message-sent"));
    });
  },
  updated() {
    this.bindElements();
    this.restoreDraft();
    this.updateState();
  },
  destroyed() {
    this.unbindElements();
  },
  bindElements() {
    const ta = this.el.querySelector("#postFormTA");
    const submit = this.el.querySelector("#submitBtn");
    if (this.ta === ta && this.submit === submit) return;

    this.unbindElements();
    this.ta = ta;
    this.submit = submit;
    if (!this.ta || !this.submit) return;

    this.onInput = () => {
      localStorage.setItem(this.storageKey, this.ta.value);
      this.updateState();
    };
    this.onKeyDown = (event) => {
      if (event.key === "Enter" && !event.shiftKey && this.valid()) {
        event.preventDefault();
        this.el.requestSubmit();
      }
    };
    this.ta.addEventListener("input", this.onInput);
    this.ta.addEventListener("keydown", this.onKeyDown);
  },
  unbindElements() {
    this.ta?.removeEventListener("input", this.onInput);
    this.ta?.removeEventListener("keydown", this.onKeyDown);
  },
  restoreDraft() {
    if (!this.ta || !this.storageKey || this.ta.value) return;
    this.ta.value = localStorage.getItem(this.storageKey) || "";
    this.updateState();
  },
  valid() {
    const length = this.ta?.value.trim().length || 0;
    return !this.ta?.disabled && length >= 2 && length <= 255;
  },
  updateState() {
    if (!this.ta || !this.submit) return;
    const valid = this.valid();
    this.submit.disabled = !valid;
    this.submit.classList.toggle("opacity-50", !valid);
    this.submit.classList.toggle("opacity-100", valid);
    this.ta.style.height = "auto";
    this.ta.style.height = `${Math.min(this.ta.scrollHeight, 64)}px`;
  },
};

Hooks.CalendarLocalDate = {
  mounted() {
    this.el.innerHTML = moment.utc(this.el.dataset.date).local().calendar();
  },
  updated() {
    this.el.innerHTML = moment.utc(this.el.dataset.date).local().calendar();
  },
};
Hooks.DateTimeLocal = DateTimeLocal;
Hooks.UpdateAttendees = {
  mounted() {
    this.handleEvent("update-attendees", ({ count }) => {
      this.el.textContent = count;

      const labelId = this.el.dataset.labelId;
      const label = labelId ? document.getElementById(labelId) : null;

      if (label) {
        label.textContent =
          count === 1 ? this.el.dataset.singular : this.el.dataset.plural;
      }
    });
  },
};
Hooks.Presenter = {
  mounted() {
    this.presenter = new Presenter(this);
    this.presenter.init();
  },
  updated() {
    this.presenter.update();
  },
};
Hooks.Manager = {
  mounted() {
    this.manager = new Manager(this);
    this.manager.init();
  },
  updated() {
    this.manager.update();
  },
  destroyed() {
    this.manager.destroy();
  },
};
const INTERACTION_DRAG_TYPE = "application/x-claper-interaction";
const isInteractionDrag = (e) =>
  e.dataTransfer &&
  Array.from(e.dataTransfer.types).includes(INTERACTION_DRAG_TYPE);

Hooks.SlideSortable = {
  mounted() {
    this.from = null;

    this.el.addEventListener("dragstart", (e) => {
      const item = e.target.closest("[data-index]");
      if (!item) return;
      this.from = parseInt(item.dataset.index);
      e.dataTransfer.effectAllowed = "move";
      e.dataTransfer.setData("text/plain", item.dataset.index);
      setTimeout(() => item.classList.add("opacity-40"), 0);
    });

    this.el.addEventListener("dragover", (e) => {
      if (this.from === null && !isInteractionDrag(e)) return;
      e.preventDefault();
      e.dataTransfer.dropEffect = "move";
      const item = e.target.closest("[data-index]");
      this.clearDropTarget();
      if (item && parseInt(item.dataset.index) !== this.from) {
        item.classList.add("ring-2", "ring-primary");
      }
    });

    this.el.addEventListener("drop", (e) => {
      e.preventDefault();
      const item = e.target.closest("[data-index]");
      if (item && this.from !== null) {
        const to = parseInt(item.dataset.index);
        if (to !== this.from) {
          this.pushEvent("reorder-slides", { from: this.from, to: to });
        }
      } else if (item && isInteractionDrag(e)) {
        const data = JSON.parse(e.dataTransfer.getData(INTERACTION_DRAG_TYPE));
        const to = parseInt(item.dataset.index);
        if (to !== data.position) {
          this.pushEvent("move-interaction", {
            id: data.id,
            type: data.type,
            to: to,
          });
        }
      }
      this.reset();
    });

    this.el.addEventListener("dragend", () => this.reset());
  },
  clearDropTarget() {
    this.el
      .querySelectorAll("[data-index]")
      .forEach((n) => n.classList.remove("ring-2", "ring-primary"));
  },
  reset() {
    this.from = null;
    this.clearDropTarget();
    this.el
      .querySelectorAll("[data-index]")
      .forEach((n) => n.classList.remove("opacity-40"));
  },
};
Hooks.InteractionDrag = {
  mounted() {
    try {
      const saved = localStorage.getItem("cc_show_all_interactions");
      if (saved === "false") {
        this.pushEvent("set-all-interactions", { show_all: false });
      }
    } catch (_) {}

    this.handleEvent("save-all-interactions", ({ show_all }) => {
      try {
        localStorage.setItem("cc_show_all_interactions", String(!!show_all));
      } catch (_) {}
    });

    this.lastInteractionListHeight = null;
    this.interactionListResizeObserver = new ResizeObserver(([entry]) => {
      const height = window.matchMedia("(min-width: 1024px)").matches
        ? Math.round(entry.contentRect.height)
        : 0;

      if (height === this.lastInteractionListHeight) return;
      this.lastInteractionListHeight = height;
      this.pushEventTo(this.el, "interaction-list-resized", { height });
    });
    this.interactionListResizeObserver.observe(this.el);

    this.dragged = null;

    const clearDropIndicators = () => {
      this.el.querySelectorAll("[data-interaction-id]").forEach((n) => {
        n.style.boxShadow = "";
      });
    };

    this.el.addEventListener("dragstart", (e) => {
      const item = e.target.closest("[data-interaction-id]");
      if (!item) return;
      this.dragged = {
        id: parseInt(item.dataset.interactionId),
        type: item.dataset.interactionType,
        position: parseInt(item.dataset.interactionPosition),
      };
      e.dataTransfer.effectAllowed = "move";
      e.dataTransfer.setData(
        INTERACTION_DRAG_TYPE,
        JSON.stringify(this.dragged),
      );
      const rect = item.getBoundingClientRect();
      const ghost = item.cloneNode(true);
      ghost.style.width = `${rect.width}px`;
      ghost.style.position = "fixed";
      ghost.style.top = "-1000px";
      ghost.style.left = "-1000px";
      ghost.style.pointerEvents = "none";
      document.body.appendChild(ghost);
      e.dataTransfer.setDragImage(
        ghost,
        e.clientX - rect.left,
        e.clientY - rect.top,
      );
      setTimeout(() => ghost.remove(), 0);
      setTimeout(() => item.classList.add("opacity-40"), 0);
    });

    this.el.addEventListener("dragover", (e) => {
      if (!this.dragged) return;
      const target = e.target.closest("[data-interaction-id]");
      clearDropIndicators();
      if (!target) return;
      const targetPos = parseInt(target.dataset.interactionPosition);
      const targetId = parseInt(target.dataset.interactionId);
      const targetType = target.dataset.interactionType;
      if (targetPos !== this.dragged.position) return;
      if (targetId === this.dragged.id && targetType === this.dragged.type) return;

      e.preventDefault();
      e.dataTransfer.dropEffect = "move";
      const rect = target.getBoundingClientRect();
      const before = e.clientY < rect.top + rect.height / 2;
      target.style.boxShadow = before
        ? "0 -2px 0 0 #3b82f6"
        : "0 2px 0 0 #3b82f6";
    });

    this.el.addEventListener("drop", (e) => {
      if (!this.dragged) return;
      const target = e.target.closest("[data-interaction-id]");
      clearDropIndicators();
      if (!target) return;
      const targetPos = parseInt(target.dataset.interactionPosition);
      const targetId = parseInt(target.dataset.interactionId);
      const targetType = target.dataset.interactionType;
      if (targetPos !== this.dragged.position) return;
      if (targetId === this.dragged.id && targetType === this.dragged.type) return;

      e.preventDefault();
      const rect = target.getBoundingClientRect();
      const before = e.clientY < rect.top + rect.height / 2;

      const siblings = Array.from(
        this.el.querySelectorAll(`[data-interaction-position="${targetPos}"]`),
      ).map((el) => ({
        type: el.dataset.interactionType,
        id: parseInt(el.dataset.interactionId),
      }));

      const draggedKey = { type: this.dragged.type, id: this.dragged.id };
      const remaining = siblings.filter(
        (s) => !(s.type === draggedKey.type && s.id === draggedKey.id),
      );
      const idx = remaining.findIndex(
        (s) => s.type === targetType && s.id === targetId,
      );
      if (idx === -1) return;
      remaining.splice(before ? idx : idx + 1, 0, draggedKey);

      this.pushEvent("reorder-interactions", {
        position: targetPos,
        keys: remaining,
      });
    });

    this.el.addEventListener("dragend", () => {
      this.dragged = null;
      clearDropIndicators();
      this.el
        .querySelectorAll("[data-interaction-id]")
        .forEach((n) => n.classList.remove("opacity-40"));
    });
  },
  destroyed() {
    this.interactionListResizeObserver.disconnect();
  },
};
Hooks.OpenPresenter = {
  open(e) {
    e.preventDefault();
    window.open(
      this.el.dataset.url,
      "newwindow",
      "width=" + window.screen.width + ",height=" + window.screen.height,
    );
  },
  mounted() {
    this.el.addEventListener("click", (e) => this.open(e));
  },
  updated() {
    this.el.removeEventListener("click", (e) => this.open(e));
    this.el.addEventListener("click", (e) => this.open(e));
  },
  destroyed() {
    this.el.removeEventListener("click", (e) => this.open(e));
  },
};

// The slide area's full screen (where the browser has no real full screen,
// e.g. iPhone) and "hide the slide" are kept as classes on <html>: LiveView
// redraws #focus-slot whenever a message or reaction arrives, and would undo
// anything set on it (2026-11-15, Jose's phone: the slide snapped back).
const htmlClass = (name, on) =>
  document.documentElement.classList.toggle(name, on);
const hasHtmlClass = (name) =>
  document.documentElement.classList.contains(name);

Hooks.AttendeeFocus = {
  mounted() {
    this.focusKey = this.el.dataset.focusKey;
    this.onClick = (event) => {
      const fullscreenButton = event.target.closest("[data-focus-fullscreen]");
      if (fullscreenButton) {
        if (document.fullscreenElement) {
          document.exitFullscreen?.();
        } else if (hasHtmlClass("cc-slide-fullscreen")) {
          htmlClass("cc-slide-fullscreen", false);
        } else {
          this.enterFullscreen();
        }
        return;
      }
    };
    this.onKeyDown = (event) => {
      if (event.key === "Escape") htmlClass("cc-slide-fullscreen", false);
    };
    this.el.addEventListener("click", this.onClick);
    document.addEventListener("keydown", this.onKeyDown);
  },
  updated() {
    const nextKey = this.el.dataset.focusKey;
    if (this.focusKey !== nextKey) {
      const composer = document.querySelector("#postFormTA");
      const badge = this.el.querySelector("#new-interaction-badge");
      if (composer && document.activeElement === composer && badge) {
        badge.classList.remove("hidden");
        window.setTimeout(() => badge.classList.add("hidden"), 3000);
      }
      this.focusKey = nextKey;
    }
    // A poll or quiz taking the slide's place ends the slide's full screen
    if (this.el.dataset.interactionMode === "true") {
      htmlClass("cc-slide-fullscreen", false);
    }
  },
  destroyed() {
    this.el.removeEventListener("click", this.onClick);
    document.removeEventListener("keydown", this.onKeyDown);
    htmlClass("cc-slide-fullscreen", false);
  },
  enterFullscreen() {
    if (!this.el.requestFullscreen) {
      htmlClass("cc-slide-fullscreen", true);
      return;
    }

    this.el.requestFullscreen().catch(() => {
      htmlClass("cc-slide-fullscreen", true);
    });
  },
};

Hooks.AttendeeCaptions = {
  mounted() {
    this.collapseKey = this.el.dataset.collapseKey;
    this.onClick = (event) => {
      if (event.target.closest("[data-caption-collapse]")) {
        localStorage.setItem(this.collapseKey, "collapsed");
        this.restoreCollapse();
        return;
      }

      if (event.target.closest("[data-caption-show]")) {
        localStorage.setItem(this.collapseKey, "expanded");
        this.restoreCollapse();
      }
    };
    this.el.addEventListener("click", this.onClick);
    this.restoreCollapse();
  },
  updated() {
    this.restoreCollapse();
  },
  destroyed() {
    htmlClass("cc-captions-collapsed", false);
    this.el.removeEventListener("click", this.onClick);
  },
  restoreCollapse() {
    const collapsed = localStorage.getItem(this.collapseKey) === "collapsed";
    htmlClass("cc-captions-collapsed", collapsed);
  },
};

Hooks.RoomReactionFab = {
  mounted() {
    this.trigger = this.el.querySelector("[data-reaction-trigger]");
    this.picker = this.el.querySelector("[data-reaction-picker]");
    this.icon = this.el.querySelector("[data-reaction-icon]");
    this.reaction = "heart";
    this.updateIcon();

    this.onPointerDown = () => {
      this.longPressed = false;
      this.pressTimer = window.setTimeout(() => {
        this.longPressed = true;
        this.openPicker();
      }, 450);
    };
    this.onPointerUp = () => {
      window.clearTimeout(this.pressTimer);
      if (!this.longPressed) this.send(this.reaction);
    };
    this.onPointerCancel = () => window.clearTimeout(this.pressTimer);
    this.onContextMenu = (event) => event.preventDefault();
    this.onClick = (event) => {
      if (event.detail === 0) this.send(this.reaction);
    };
    this.onKeyDown = (event) => {
      if (["ArrowUp", "ArrowDown"].includes(event.key)) {
        event.preventDefault();
        this.openPicker();
        this.picker.querySelector("[data-reaction]")?.focus();
      } else if (event.key === "Escape") {
        this.closePicker();
      }
    };
    this.onPickerClick = (event) => {
      const button = event.target.closest("[data-reaction]");
      if (!button) return;
      this.send(button.dataset.reaction);
      this.closePicker();
      this.trigger.focus();
    };
    this.onPickerKeyDown = (event) => {
      if (event.key === "Escape") {
        this.closePicker();
        this.trigger.focus();
      }
    };

    this.trigger.addEventListener("pointerdown", this.onPointerDown);
    this.trigger.addEventListener("pointerup", this.onPointerUp);
    this.trigger.addEventListener("pointercancel", this.onPointerCancel);
    this.trigger.addEventListener("contextmenu", this.onContextMenu);
    this.trigger.addEventListener("click", this.onClick);
    this.trigger.addEventListener("keydown", this.onKeyDown);
    this.picker.addEventListener("click", this.onPickerClick);
    this.picker.addEventListener("keydown", this.onPickerKeyDown);
  },
  destroyed() {
    window.clearTimeout(this.pressTimer);
    this.trigger.removeEventListener("pointerdown", this.onPointerDown);
    this.trigger.removeEventListener("pointerup", this.onPointerUp);
    this.trigger.removeEventListener("pointercancel", this.onPointerCancel);
    this.trigger.removeEventListener("contextmenu", this.onContextMenu);
    this.trigger.removeEventListener("click", this.onClick);
    this.trigger.removeEventListener("keydown", this.onKeyDown);
    this.picker.removeEventListener("click", this.onPickerClick);
    this.picker.removeEventListener("keydown", this.onPickerKeyDown);
  },
  send(reaction) {
    this.reaction = reaction;
    this.updateIcon();
    this.pushEvent("global-react", { type: reaction });
  },
  updateIcon() {
    this.icon.src = `/images/icons/${this.reaction}.svg`;
  },
  openPicker() {
    this.picker.classList.remove("hidden");
    this.picker.classList.add("flex");
    this.trigger.setAttribute("aria-expanded", "true");
  },
  closePicker() {
    this.picker.classList.add("hidden");
    this.picker.classList.remove("flex");
    this.trigger.setAttribute("aria-expanded", "false");
  },
};

Hooks.GlobalReacts = {
  mounted() {
    this.svgCache = {};
    this.queue = [];
    this.activeReactions = new Map();
    this.sequence = 0;
    this.drainTimer = null;
    this.preloadSVGs();

    this.globalReactRef = this.handleEvent("global-react", (data) => {
      if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
      if (!this.svgTypes.includes(data.type)) return;

      this.queue.push(data.type);
      if (this.queue.length > 30) this.queue.shift();
      this.scheduleDrain(0);
    });
    this.resetGlobalReactRef = this.handleEvent("reset-global-react", () =>
      this.reset(),
    );
  },

  destroyed() {
    this.removeHandleEvent?.(this.globalReactRef);
    this.removeHandleEvent?.(this.resetGlobalReactRef);
    this.reset();
  },

  get svgTypes() {
    return ["heart", "hundred", "clap", "raisehand"];
  },

  preloadSVGs() {
    this.svgTypes.forEach((type) => {
      fetch(`/images/icons/${type}.svg`)
        .then((response) => response.text())
        .then((svgContent) => {
          this.svgCache[type] = svgContent;
          this.scheduleDrain(0);
        })
        .catch((error) => {
          this.svgCache[type] = null;
          this.queue = this.queue.filter((queuedType) => queuedType !== type);
          console.error(`Error loading SVG for ${type}:`, error);
        });
    });
  },

  scheduleDrain(delay = 120) {
    if (this.drainTimer !== null || this.queue.length === 0) return;

    this.drainTimer = window.setTimeout(() => {
      this.drainTimer = null;
      this.drain();
    }, delay);
  },

  drain() {
    if (this.queue.length === 0) return;
    if (this.activeReactions.size >= 12) {
      this.scheduleDrain(100);
      return;
    }

    const type = this.queue[0];
    const svgContent = this.svgCache[type];

    if (svgContent === undefined) {
      this.scheduleDrain(100);
      return;
    }

    this.queue.shift();
    if (svgContent) this.play(svgContent);
    this.scheduleDrain();
  },

  play(svgContent) {
    const container = document.createElement("div");
    container.innerHTML = svgContent;
    const svgElement = container.firstElementChild;
    if (!svgElement) return;

    const animationClass =
      this.sequence++ % 2 === 0
        ? "react-animation--short"
        : "react-animation--long";

    svgElement.classList.add(
      "react-animation",
      animationClass,
      "absolute",
      "transform",
      "opacity-0",
      ...(this.el.dataset.className || "h-12 w-12").split(" "),
    );
    svgElement.style.left = `${15 + Math.random() * 70}%`;
    svgElement.style.bottom = "1rem";

    let removalTimer;
    const cleanup = () => {
      window.clearTimeout(removalTimer);
      this.activeReactions.delete(svgElement);
      svgElement.remove();
      this.scheduleDrain(0);
    };

    svgElement.addEventListener("animationend", cleanup, { once: true });
    removalTimer = window.setTimeout(cleanup, 2300);
    this.activeReactions.set(svgElement, removalTimer);
    this.el.appendChild(svgElement);
  },

  reset() {
    this.queue = [];
    window.clearTimeout(this.drainTimer);
    this.drainTimer = null;
    this.activeReactions?.forEach((timer, element) => {
      window.clearTimeout(timer);
      element.remove();
    });
    this.activeReactions?.clear();
    this.el.innerHTML = "";
  },
};
Hooks.WelcomeEarly = {
  mounted() {
    if (localStorage.getItem("welcome-early") !== "false") {
      this.el.style.display = "block";
      this.el.children[0].addEventListener("click", (e) => {
        e.preventDefault();
        localStorage.setItem("welcome-early", "false");
        this.el.style.display = "none";
      });
    }
  },
  destroyed() {
    this.el.children[0].removeEventListener("click", (e) => {
      e.preventDefault();
      localStorage.setItem("welcome-early", "false");
      this.el.style.display = "none";
    });
  },
};
Hooks.ClickFeedback = {
  clicked(e) {
    this.el.className = "animate__animated animate__rubberBand animate__faster";
    setTimeout(() => {
      this.el.className = "";
    }, 500);
  },
  mounted() {
    this.el.addEventListener("click", (e) => this.clicked(e));
  },
  destroyed() {
    this.el.removeEventListener("click", (e) => this.clicked(e));
  },
};
// QR codes scan best dark-on-light, so they stay that way in both themes:
// dark theme, button text on the white button color; light theme, page text
// on the white card color (the light theme's button color is near-black).
function qrColors() {
  const light = (
    document.documentElement.getAttribute("data-theme") || ""
  ).includes("light");
  return light
    ? { dots: themeColor("base-content"), background: themeColor("base-200") }
    : {
        dots: themeColor("primary-content"),
        background: themeColor("primary"),
      };
}

Hooks.QRCode = {
  draw() {
    // The app's own address (data-url, from BASE_URL) so the code works for
    // phones however this screen was opened; the browser's address otherwise.
    var url =
      this.el.dataset.url ||
      (this.el.dataset.code
        ? window.location.protocol +
          "//" +
          window.location.host +
          "/e/" +
          this.el.dataset.code
        : window.location.href);
    // Dynamic: as big as the box CSS gives it (.join-qr, from the window's
    // smaller side), redrawn when the window is resized.
    var size = this.el.dataset.dynamic
      ? Math.max(
          120,
          Math.floor(
            Math.min(
              this.el.getBoundingClientRect().width,
              this.el.getBoundingClientRect().height,
            ),
          ),
        )
      : parseInt(this.el.dataset.size || "240", 10);

    // A light border (quiet zone) around the big-screen code: cameras read
    // it far more reliably from across a room than with dark modules touching
    // the dark page.
    var margin = this.el.dataset.dynamic ? Math.round(size * 0.06) : 0;

    if (this.qrCode == null) {
      this.qrCode = new QRCodeStyling({
        width: size,
        height: size,
        margin: margin,
        data: url,
        cornersSquareOptions: {
          type: "square",
        },
        dotsOptions: {
          type: "square",
          color: qrColors().dots,
        },
        backgroundOptions: {
          color: qrColors().background,
        },
        imageOptions: {
          crossOrigin: "anonymous",
          imageSize: 0.6,
          margin: 10,
        },
      });
      this.qrCode.append(this.el);
    } else {
      this.qrCode.update({
        width: size,
        height: size,
        margin: margin,
      });
    }
  },
  mounted() {
    this.onResize = this.draw.bind(this);
    window.addEventListener("resize", this.onResize);
    // Dynamic codes follow their box (e.g. the join screen shrinks it while
    // the start time shows), not only the window.
    if (this.el.dataset.dynamic && window.ResizeObserver) {
      this.observer = new ResizeObserver(() => this.draw());
      this.observer.observe(this.el);
    }
    this.draw();
  },
  updated() {},
  destroyed() {
    window.removeEventListener("resize", this.onResize);
    if (this.observer) this.observer.disconnect();
  },
};

Hooks.TicketTilt = {
  // Writes tilt/glare values as CSS vars on <html> rather than inline
  // styles on the ticket: the countdown patches this subtree every
  // second and morphdom would wipe inline styles mid-animation.
  mounted() {
    if (
      !window.matchMedia("(pointer: fine)").matches ||
      window.matchMedia("(prefers-reduced-motion: reduce)").matches
    ) {
      return;
    }

    this.root = document.documentElement;
    this.frame = null;

    this.onMove = (e) => {
      this.lastEvent = e;
      if (this.frame) return;
      this.frame = requestAnimationFrame(() => {
        this.frame = null;
        const r = this.el.getBoundingClientRect();
        const x = this.lastEvent.clientX - r.left;
        const y = this.lastEvent.clientY - r.top;
        const px = x / r.width - 0.5;
        const py = y / r.height - 0.5;
        this.root.style.setProperty("--tilt-ry", (px * 10).toFixed(2) + "deg");
        this.root.style.setProperty("--tilt-rx", (py * -8).toFixed(2) + "deg");
        this.root.style.setProperty("--glare-x", x.toFixed(0) + "px");
        this.root.style.setProperty("--glare-y", y.toFixed(0) + "px");
        this.root.style.setProperty("--glare-o", "1");
      });
    };

    this.onLeave = () => {
      if (this.frame) {
        cancelAnimationFrame(this.frame);
        this.frame = null;
      }
      this.root.style.setProperty("--tilt-rx", "0deg");
      this.root.style.setProperty("--tilt-ry", "0deg");
      this.root.style.setProperty("--glare-o", "0");
    };

    this.el.addEventListener("mousemove", this.onMove);
    this.el.addEventListener("mouseleave", this.onLeave);
  },
  destroyed() {
    if (!this.onMove) return;
    this.el.removeEventListener("mousemove", this.onMove);
    this.el.removeEventListener("mouseleave", this.onLeave);
    if (this.frame) cancelAnimationFrame(this.frame);
    ["--tilt-rx", "--tilt-ry", "--glare-x", "--glare-y", "--glare-o"].forEach(
      (p) => document.documentElement.style.removeProperty(p),
    );
  },
};

Hooks.Dropdown = {
  mounted() {
    this.el.addEventListener("click", (e) => {
      this.el.classList.toggle("hidden");
    });
  },
};

Hooks.AdminChart = {
  mounted() {
    const chartType = this.el.dataset.chartType;
    const canvasId = this.el.querySelector("canvas").id;
    const data = JSON.parse(this.el.dataset.chartData);

    if (chartType === "users") {
      window.AdminCharts.createUsersChart(canvasId, data);
    } else if (chartType === "events") {
      window.AdminCharts.createEventsChart(canvasId, data);
    }

    this.handleEvent("update_chart", (newData) => {
      window.AdminCharts.updateChart(canvasId, newData);
    });
  },

  updated() {
    const chartType = this.el.dataset.chartType;
    const canvasId = this.el.querySelector("canvas").id;
    const data = JSON.parse(this.el.dataset.chartData);

    if (chartType === "users") {
      window.AdminCharts.createUsersChart(canvasId, data);
    } else if (chartType === "events") {
      window.AdminCharts.createEventsChart(canvasId, data);
    }
  },

  destroyed() {
    const canvasId = this.el.querySelector("canvas").id;
    window.AdminCharts.destroyChart(canvasId);
  },
};

Hooks.CSVDownloader = {
  mounted() {
    this.handleEvent("download_csv", ({ filename, content }) => {
      const blob = new Blob([content], { type: "text/csv" });
      const url = window.URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = filename;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      window.URL.revokeObjectURL(url);
    });
  },
};

Hooks.TranscriptionCapture = {
  mounted() {
    this.audioCapture = null;
    this.handleEvent("transcription-state", ({ enabled }) => {
      if (enabled) {
        this.startCapture();
      } else {
        this.stopCapture();
      }
    });
  },
  startCapture() {
    if (this.audioCapture) return;
    const eventUuid = this.el.dataset.eventUuid;
    const audioToken = this.el.dataset.audioToken;
    const savedDeviceId = localStorage.getItem(`mic-${eventUuid}`);
    this.audioCapture = new AudioCapture(eventUuid, audioToken);
    this.audioCapture.start(savedDeviceId || null);
  },
  stopCapture() {
    if (this.audioCapture) {
      this.audioCapture.stop();
      this.audioCapture = null;
    }
  },
  destroyed() {
    this.stopCapture();
  },
};

// The captions form's microphone list. It never asks for the microphone
// itself (Apple principles review, 2026-11-22): the browser asks once, when
// captions are switched on (AudioCapture). Until then the list offers the
// default microphone, plus the others by name when the browser already
// allows the microphone. Once captions start, the names fill in.
Hooks.MicSelector = {
  mounted() {
    if (!navigator.mediaDevices) {
      console.warn("MicSelector: mediaDevices unavailable (requires HTTPS)");
      return;
    }
    this.key = `mic-${this.el.dataset.eventUuid}`;
    this.onChange = () => {
      try {
        localStorage.setItem(this.key, this.el.value);
      } catch (_e) {}
    };
    this.refresh = () => this.populateDevices();
    this.el.addEventListener("change", this.onChange);
    navigator.mediaDevices.addEventListener("devicechange", this.refresh);
    window.addEventListener("cc:microphone-allowed", this.refresh);
    this.populateDevices();
  },
  destroyed() {
    if (!navigator.mediaDevices) return;
    navigator.mediaDevices.removeEventListener("devicechange", this.refresh);
    window.removeEventListener("cc:microphone-allowed", this.refresh);
  },
  async populateDevices() {
    let devices = [];
    try {
      devices = await navigator.mediaDevices.enumerateDevices();
    } catch (_e) {}
    // Without permission, browsers list no ids or names
    const named = devices.filter(
      (d) => d.kind === "audioinput" && d.deviceId && d.deviceId !== "default",
    );
    const select = this.el;
    select.innerHTML = "";
    const first = document.createElement("option");
    first.value = "";
    first.textContent = select.dataset.defaultLabel;
    select.appendChild(first);
    named.forEach((device, i) => {
      const opt = document.createElement("option");
      opt.value = device.deviceId;
      opt.textContent = device.label || `${select.dataset.otherLabel} ${i + 1}`;
      select.appendChild(opt);
    });
    let saved = null;
    try {
      saved = localStorage.getItem(this.key);
    } catch (_e) {}
    if (saved && named.some((d) => d.deviceId === saved)) select.value = saved;
  },
};

// Merge our custom hooks with the existing hooks
Object.assign(Hooks, CustomHooks);

// Before LiveView connects, so its click listener runs first (alert_dialog.js).
installAlertDialog();

// Toasts (toaster.js): flash messages and ccToast() / Toast.push/4.
if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", installToaster);
} else {
  installToaster();
}

let liveSocket = new LiveSocket("/live", Socket, {
  params: {
    _csrf_token: csrfToken,
    tz: Intl.DateTimeFormat().resolvedOptions().timeZone,
    host: window.location.host,
  },
  hooks: Hooks,
});

// Show progress bar on live navigation and form submits
let topBarScheduled = undefined;
topbar.config({
  barColors: { 0: themeColor("primary") },
  shadowColor: themeColor("scrim", 0.3),
});
window.addEventListener("phx:page-loading-start", (info) => {
  if (!topBarScheduled) {
    topBarScheduled = setTimeout(() => topbar.show(), 500);
  }
});
window.addEventListener("phx:page-loading-stop", (info) => {
  clearTimeout(topBarScheduled);
  topBarScheduled = undefined;
  topbar.hide();
});

const onlineUserTemplate = function (user) {
  return `
    <div id="online-user">
      <strong class="text-base-content">aaa</strong>
    </div>
  `;
};

let presences = {};
liveSocket.on("presence_state", (state) => {
  presences = Presence.syncState(presences, state);
});

// connect if there are any LiveViews on the page
liveSocket.connect();

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket;

// LTI pages' buttons (no inline onclick: the Content-Security-Policy forbids
// inline scripts, docs/SECURITY.md)
document.addEventListener("click", (e) => {
  const button = e.target.closest("[data-lti-action]");
  if (!button) return;

  if (button.dataset.ltiAction === "finish-registration") {
    // LTI Dynamic Registration: tell the platform we're done
    (window.opener || window.parent).postMessage(
      { subject: "org.imsglobal.lti.close" },
      "*",
    );
    if (window.parent === window) window.close();
  } else if (button.dataset.ltiAction === "close-window") {
    window.close();
  }
});

// The landing page's Join / Log in panels (assets/js/landing.js)
installLanding();

// Show / hide buttons on password fields (assets/js/password_reveal.js)
installPasswordReveal(liveSocket);

// Tooltips on any element with data-tooltip (assets/js/tooltip.js)
installTooltips();
