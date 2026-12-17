// Client hooks for the slide-out Help drawer (HelpPanel) and the full Help
// handbook (/help, HelpPage). Handles smooth scroll + highlight to matched
// section headings, internal cross-links inside the drawer, Escape-to-close,
// and debounced search-miss reporting.

const MISS_DELAY_MS = 1200;

function flashHeading(el) {
  if (!el) return;
  el.classList.remove("help-section-highlight");
  // Force reflow so re-clicking the same section restarts the animation.
  void el.offsetWidth;
  el.classList.add("help-section-highlight");
}

function scrollToSection(container, sectionId) {
  if (!container) return;
  if (!sectionId) {
    container.scrollTo({ top: 0, behavior: "smooth" });
    return;
  }

  const heading = container.querySelector(
    `[data-help-heading="${CSS.escape(sectionId)}"]`,
  );
  if (!heading) {
    container.scrollTo({ top: 0, behavior: "smooth" });
    return;
  }

  heading.scrollIntoView({ behavior: "smooth", block: "start" });
  flashHeading(heading);
}

export const HelpPanel = {
  mounted() {
    this.missTimer = null;
    this.lastMiss = "";

    this.handleEvent("help:scroll-to", ({ container, section }) => {
      requestAnimationFrame(() => {
        const body = document.getElementById(container || "help-panel-body");
        scrollToSection(body, section);
      });
    });

    this.onKeyDown = (e) => {
      if (e.key === "Escape" && this.el.dataset.open === "true") {
        // Don't hijack Escape when a modal dialog is open above the shelf.
        if (document.querySelector(".modal.modal-open, dialog[open]")) return;
        this.pushEventTo(this.el, "close", {});
      }
    };
    window.addEventListener("keydown", this.onKeyDown);

    // Clicking a /help/<slug>#<section> cross-link inside the drawer opens
    // that guide inline rather than leaving the user's current page.
    this.onClick = (e) => {
      const link = e.target.closest("a[data-help-link]");
      if (!link || !this.el.contains(link)) return;
      if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
      e.preventDefault();
      this.pushEventTo(this.el, "read_guide", {
        slug: link.dataset.helpLink,
        section: link.dataset.helpSection || "",
      });
    };
    this.el.addEventListener("click", this.onClick);

    this.scheduleMiss();
  },

  updated() {
    this.scheduleMiss();
  },

  destroyed() {
    window.removeEventListener("keydown", this.onKeyDown);
    this.el.removeEventListener("click", this.onClick);
    if (this.missTimer) clearTimeout(this.missTimer);
  },

  scheduleMiss() {
    const query = (this.el.dataset.missQuery || "").trim();
    if (query === this.lastMiss) return;
    if (this.missTimer) clearTimeout(this.missTimer);
    this.lastMiss = query;
    if (query.length < 3) return;

    this.missTimer = setTimeout(() => {
      if ((this.el.dataset.missQuery || "").trim() === query) {
        this.pushEventTo(this.el, "record_miss", { query });
      }
    }, MISS_DELAY_MS);
  },
};

export const HelpPage = {
  mounted() {
    this.missTimer = null;
    this.lastMiss = "";
    this.scrollToHash();
    this.scheduleMiss();
  },

  updated() {
    this.scrollToHash();
    this.scheduleMiss();
  },

  destroyed() {
    if (this.missTimer) clearTimeout(this.missTimer);
  },

  scrollToHash() {
    const rawHash = window.location.hash || "";
    const id = decodeURIComponent(rawHash.replace(/^#/, ""));
    if (!id) return;

    requestAnimationFrame(() => {
      const heading = this.el.querySelector(
        `[data-help-heading="${CSS.escape(id)}"]`,
      );
      if (heading) {
        heading.scrollIntoView({ behavior: "smooth", block: "start" });
        flashHeading(heading);
      }
    });
  },

  scheduleMiss() {
    const query = (this.el.dataset.missQuery || "").trim();
    if (query === this.lastMiss) return;
    if (this.missTimer) clearTimeout(this.missTimer);
    this.lastMiss = query;
    if (query.length < 3) return;

    this.missTimer = setTimeout(() => {
      if ((this.el.dataset.missQuery || "").trim() === query) {
        this.pushEvent("record_miss", { query });
      }
    }, MISS_DELAY_MS);
  },
};
