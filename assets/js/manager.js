import { tns } from "tiny-slider";

export class Manager {
  constructor(context) {
    this.context = context;
    this.currentPage = parseInt(context.el.dataset.currentPage);
    this.maxPage = parseInt(context.el.dataset.maxPage);
    
    localStorage.setItem("slide-position", this.currentPage);
  }

  init() {
    // CC Remote follows the manage screen last in front (docs/INTRO.md,
    // decision 17): say so when this window or tab gets focus.
    this.onFront = () => {
      if (document.visibilityState === "visible") {
        this.context.pushEventTo(this.context.el, "remote-focus", {});
      }
    };
    window.addEventListener("focus", this.onFront);
    document.addEventListener("visibilitychange", this.onFront);

    this.context.handleEvent("page-manage", (data) => {
      var el = document.getElementById("slide-preview-" + data.current_page);

      if (el) {
        setTimeout(
          () => {
            const slidesLayout = document.getElementById("slides-layout");
            const layoutWidth = slidesLayout.clientWidth;
            const elementWidth = el.children[0].scrollWidth;
            const scrollPosition =
              el.children[0].offsetLeft - layoutWidth / 2 + elementWidth / 2;

            slidesLayout.scrollTo({
              left: scrollPosition,
            });
          },
          data.timeout ? data.timeout : 0
        );
      }
    });

    window.addEventListener("keydown", (e) => {
      if ((e.target.tagName || "").toLowerCase() != "input") {

        // Start event / Back to intro (docs/INTRO.md, decision 17): Shift+G
        // and Shift+I, for CC Remote. They act at once: the remote asks for a
        // second tap first. Separate keys, not a toggle, so a remote that is
        // out of date can only repeat what's already true.
        if (e.shiftKey && (e.key === "G" || e.key === "I")) {
          e.preventDefault();
          this.context.pushEventTo(this.context.el, e.key === "G" ? "start-event" : "back-to-intro", {});
          return;
        }

        switch (e.key) {
          case "ArrowLeft":
          case "PageUp":
            e.preventDefault();
            this.prevPage();
            break;
          case "ArrowRight":
          case "PageDown":
            e.preventDefault();
            this.nextPage();
            break;
        }
      }
    });

    this.initPreview();
  }

  initPreview() {
    var preview = document.getElementById("preview");

    if (preview) {
      let isDragging = false;
      let startX, startY;

      let originalSnap = localStorage.getItem("preview-position");
      if (originalSnap) {
        let snaps = originalSnap.split(":");
        const windowWidth = window.innerWidth;
        const windowHeight = window.innerHeight;
        const previewWidth = preview.offsetWidth;
        const previewHeight = preview.offsetHeight;

        const left = Math.min(Math.max(parseInt(snaps[0]), 0), windowWidth - previewWidth);
        const top = Math.min(Math.max(parseInt(snaps[1]), 0), windowHeight - previewHeight);

        preview.style.left = `${left}px`;
        preview.style.top = `${top}px`;
      }

      const startDrag = (e) => {
        isDragging = true;
        startX = (e.clientX || e.touches[0].clientX) - preview.offsetLeft;
        startY = (e.clientY || e.touches[0].clientY) - preview.offsetTop;
      };

      const drag = (e) => {
        if (!isDragging) return;

        e.preventDefault();

        const clientX = e.clientX || e.touches[0].clientX;
        const clientY = e.clientY || e.touches[0].clientY;

        const newX = clientX - startX;
        const newY = clientY - startY;

        preview.style.left = `${newX}px`;
        preview.style.top = `${newY}px`;
      };

      const endDrag = () => {
        if (!isDragging) return;
        isDragging = false;

        const windowWidth = window.innerWidth;
        const windowHeight = window.innerHeight;
        const previewRect = preview.getBoundingClientRect();
        const padding = 20; // Add 20px padding

        let snapX, snapY;

        if (previewRect.left < windowWidth / 2) {
          snapX = padding;
        } else {
          snapX = windowWidth - previewRect.width - padding;
        }

        if (previewRect.top < windowHeight / 2) {
          snapY = padding;
        } else {
          snapY = windowHeight - previewRect.height - padding;
        }

        preview.style.transition = "left 0.3s ease-out, top 0.3s ease-out";
        preview.style.left = `${snapX}px`;
        preview.style.top = `${snapY}px`;

        localStorage.setItem("preview-position", `${snapX}:${snapY}`);

        // Remove the transition after it's complete
        setTimeout(() => {
          preview.style.transition = "";
        }, 300);
      };

      preview.addEventListener("mousedown", startDrag);
      preview.addEventListener("touchstart", startDrag);

      document.addEventListener("mousemove", drag);
      document.addEventListener("touchmove", drag);

      document.addEventListener("mouseup", endDrag);
      document.addEventListener("touchend", endDrag);
    }
  }

  destroy() {
    window.removeEventListener("focus", this.onFront);
    document.removeEventListener("visibilitychange", this.onFront);
  }

  update() {
    this.currentPage = parseInt(this.context.el.dataset.currentPage);
    var el = document.getElementById("slide-preview-" + this.currentPage);

    if (el) {
      setTimeout(() => {
        const slidesLayout = document.getElementById("slides-layout");
        const layoutWidth = slidesLayout.clientWidth;
        const elementWidth = el.children[0].scrollWidth;
        const scrollPosition =
          el.children[0].offsetLeft - layoutWidth / 2 + elementWidth / 2;

        slidesLayout.scrollTo({
          left: scrollPosition,
          behavior: "smooth",
        });
      }, 50);
    }

    this.initPreview();
  }

  nextPage() {
    if (this.currentPage == this.maxPage - 1) return;

    this.currentPage += 1;
    localStorage.setItem("slide-position", this.currentPage);
    this.context.pushEventTo(this.context.el, "current-page", {
      page: this.currentPage.toString(),
    });
  }

  prevPage() {
    if (this.currentPage == 0) return;

    this.currentPage -= 1;
    localStorage.setItem("slide-position", this.currentPage);
    this.context.pushEventTo(this.context.el, "current-page", {
      page: this.currentPage.toString(),
    });
  }
}
