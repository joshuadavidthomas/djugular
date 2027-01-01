#!/usr/bin/env bash
set -euo pipefail

# Reproducibly bundles pinned @ui-sdk/web light-DOM web components into a single
# self-contained, CSP-safe static asset embedded in src/djugular.ui/runtime.blood.
# No relative chunk imports: works cleanly with hashed production static filenames.

UISDK_VERSION="0.1.0-beta.26"
ESBUILD_VERSION="0.25.0"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/src/djugular.ui/runtime.blood"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/djugular-ui-sdk.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

cd "$TMP"
npm init -y >/dev/null 2>&1
npm install --no-audit --no-fund --save-exact \
  "@ui-sdk/web@${UISDK_VERSION}" \
  "@ui-sdk/core@${UISDK_VERSION}" \
  "esbuild@${ESBUILD_VERSION}" >/dev/null 2>&1

cat <<'EOF' > entry.js
import "@ui-sdk/web/dialog";
import "@ui-sdk/web/alert-dialog";
import "@ui-sdk/web/drawer";
import "@ui-sdk/web/menu";
import "@ui-sdk/web/tabs";
import "@ui-sdk/web/popover";
import "@ui-sdk/web/tooltip";
import "@ui-sdk/web/combobox";
import "@ui-sdk/web/command";
import "@ui-sdk/web/select";
import "@ui-sdk/web/otp-input";
import "@ui-sdk/web/switch";
import { toast, createToaster } from "@ui-sdk/web/toast";

const djugularUi = {
  version: "0.1.0-beta.26",
  toast,
  createToaster,
};
if (typeof window !== "undefined") {
  window.djugularUi = djugularUi;
}

function hydrateToasts(root) {
  if (!root || (root.nodeType !== 1 && root.nodeType !== 9)) return;
  const templates = [];
  if (root.matches && root.matches("template[data-ui-toast]")) templates.push(root);
  if (root.querySelectorAll) {
    for (const el of root.querySelectorAll("template[data-ui-toast]")) templates.push(el);
  }
  for (const tpl of templates) {
    if (tpl.dataset.uiToastHydrated === "1") continue;
    tpl.dataset.uiToastHydrated = "1";
    const tone = tpl.dataset.tone || "info";
    const title = (tpl.dataset.title || "").trim();
    const body = (tpl.content ? tpl.content.textContent : tpl.textContent || "").trim();
    const heading = title || body;
    const opts = title && body ? { description: body } : undefined;
    if (!heading) { tpl.remove(); continue; }
    if (tone === "success") toast.success(heading, opts);
    else if (tone === "error" || tone === "danger") toast.error(heading, opts);
    else if (tone === "warning") toast.warning(heading, opts);
    else toast.info(heading, opts);
    tpl.remove();
  }
}

function safeSameOriginUrl(href) {
  if (!href || typeof href !== "string") return null;
  const trimmed = href.trim();
  // Reject protocol-relative (`//evil.com`) and backslash-relative (`/\evil.com`) URLs up front.
  if (trimmed.startsWith("//") || trimmed.startsWith("/\\") || trimmed.startsWith("\\")) return null;
  try {
    const parsed = new URL(trimmed, window.location.href);
    if (parsed.protocol !== "http:" && parsed.protocol !== "https:") return null;
    if (parsed.origin !== window.location.origin) return null;
    return parsed.href;
  } catch (_) {
    return null;
  }
}

function closeOverlay(el) {
  if (!el) return;
  if (typeof el.close === "function") el.close();
  else if ("open" in el) el.open = false;
}

function closeContainingOverlay(node) {
  if (!node || !node.closest) return;
  const direct = node.closest("ui-dialog, ui-drawer, ui-alert-dialog, ui-popover");
  if (direct) { closeOverlay(direct); return; }
  // @ui-sdk/web portals overlay content panels under document.body.
  const panel = node.closest("ui-dialog-content, ui-drawer-content, ui-alert-dialog-content, ui-popover-content");
  if (!panel) return;
  const tag = panel.tagName.toLowerCase().replace(/-content$/, "");
  document.querySelectorAll(tag).forEach((el) => {
    if ("open" in el && el.open) closeOverlay(el);
  });
}

function activateNavItem(item, skipNativeAnchor) {
  if (!item) return;
  const innerLink = item.querySelector ? item.querySelector("a[href]") : null;
  if (innerLink) {
    if (skipNativeAnchor) return;
    closeContainingOverlay(item);
    innerLink.click();
    return;
  }
  const href = item.getAttribute ? item.getAttribute("data-ui-href") || "" : "";
  const dest = safeSameOriginUrl(href);
  if (!dest) return;
  closeContainingOverlay(item);
  window.location.assign(dest);
}

function wireNavigation() {
  let clickedAnchor = null;
  document.addEventListener("pointerdown", (ev) => {
    clickedAnchor = ev.target && ev.target.closest ? ev.target.closest("a[href]") : null;
  }, true);
  document.addEventListener("click", (ev) => {
    const closeBtn = ev.target && ev.target.closest ? ev.target.closest("[data-ui-close]") : null;
    if (closeBtn) closeContainingOverlay(closeBtn);
    setTimeout(() => { clickedAnchor = null; }, 0);
  }, true);

  // @ui-sdk/web dispatches `select` (non-bubbling on UI-MENU-ITEM) and `action` (non-bubbling on UI-COMMAND).
  // Use capture phase so we observe them on document without interfering with stopPropagation or defaultPrevented.
  document.addEventListener("select", (ev) => {
    if (ev.defaultPrevented) return;
    const target = ev.target;
    const submitItem = target && target.closest ? target.closest("ui-menu-item[data-ui-submit-name]") : null;
    if (submitItem) {
      const form = submitItem.closest ? submitItem.closest("form") : null;
      if (form) {
        const sname = submitItem.getAttribute("data-ui-submit-name") || "";
        const sval = submitItem.getAttribute("data-ui-submit-value") || "1";
        if (sname) {
          let hidden = form.querySelector("input[data-ui-split-hidden]");
          if (!hidden) {
            hidden = document.createElement("input");
            hidden.type = "hidden";
            hidden.setAttribute("data-ui-split-hidden", "1");
            form.appendChild(hidden);
          }
          hidden.name = sname;
          hidden.value = sval;
        }
        if (typeof form.requestSubmit === "function") form.requestSubmit();
        else form.submit();
      }
      return;
    }
    const item = target && target.closest ? target.closest("ui-menu-item[data-ui-href], ui-command-item[data-ui-href]") : null;
    if (!item) return;
    const skip = !!(clickedAnchor && item.contains(clickedAnchor));
    activateNavItem(item, skip);
  }, true);

  document.addEventListener("action", (ev) => {
    if (ev.defaultPrevented) return;
    const target = ev.target;
    if (!target) return;
    let item = target.closest ? target.closest("ui-command-item[data-ui-href], ui-menu-item[data-ui-href]") : null;
    if (!item && target.tagName === "UI-COMMAND") {
      const val = ev.detail && (ev.detail.value ?? (ev.detail.item && ev.detail.item.value));
      if (val != null) {
        const candidates = target.querySelectorAll("ui-command-item[data-ui-href]");
        for (const el of candidates) {
          if (el.getAttribute("value") === String(val)) { item = el; break; }
        }
      }
      if (!item) {
        item = target.querySelector("ui-command-item[data-highlighted][data-ui-href]");
      }
    }
    if (!item) return;
    const skip = !!(clickedAnchor && item.contains(clickedAnchor));
    activateNavItem(item, skip);
  }, true);
}

function wireInputGroups() {
  document.addEventListener("click", (ev) => {
    const clearBtn = ev.target && ev.target.closest ? ev.target.closest("[data-ui-clear]") : null;
    if (clearBtn) {
      const grp = clearBtn.closest(".ui-input-group");
      const inp = grp ? grp.querySelector("input, textarea") : null;
      if (inp) {
        inp.value = "";
        inp.dispatchEvent(new Event("input", { bubbles: true }));
        inp.dispatchEvent(new Event("change", { bubbles: true }));
        inp.focus();
      }
      return;
    }

    const copyBtn = ev.target && ev.target.closest ? ev.target.closest("[data-ui-copy]") : null;
    if (copyBtn) {
      const grp = copyBtn.closest(".ui-input-group");
      const inp = grp ? grp.querySelector("input, textarea") : null;
      const text = inp ? inp.value : (copyBtn.getAttribute("data-ui-copy") || "");
      if (text && navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
        navigator.clipboard.writeText(text).then(() => {
          const said = copyBtn.getAttribute("aria-label") || "Copy";
          if (copyBtn.hasAttribute("data-copied")) return;
          copyBtn.setAttribute("data-copied", "1");
          copyBtn.setAttribute("aria-label", "Copied");
          setTimeout(() => {
            copyBtn.removeAttribute("data-copied");
            copyBtn.setAttribute("aria-label", said);
          }, 1500);
        }).catch(() => {});
      }
      return;
    }

    const revealBtn = ev.target && ev.target.closest ? ev.target.closest("[data-ui-reveal]") : null;
    if (revealBtn) {
      const grp = revealBtn.closest(".ui-input-group");
      const inp = grp ? grp.querySelector("input") : null;
      if (inp) {
        const show = inp.type === "password";
        inp.type = show ? "text" : "password";
        revealBtn.setAttribute("aria-pressed", show ? "true" : "false");
        revealBtn.setAttribute("aria-label", show ? "Hide password" : "Show password");
      }
    }
  });
}

function wireSubmitLoading() {
  document.addEventListener("submit", (ev) => {
    const form = ev.target;
    if (!form || form.tagName !== "FORM" || ev.defaultPrevented) return;
    const btns = form.querySelectorAll("button[data-ui-loading-submit]");
    for (const btn of btns) {
      if (btn.disabled) { ev.preventDefault(); return; }
      btn.setAttribute("data-loading", "1");
      btn.setAttribute("aria-busy", "true");
      // Defer disabling one tick so the browser includes the clicked button's name/value in the POST body.
      setTimeout(() => { btn.disabled = true; }, 0);
    }
  });
}

function wireComboboxEnhancements() {
  // Never let Enter inside a combobox input submit an enclosing form unintentionally.
  // Listen in bubble phase so @ui-sdk/web handles Enter first (selecting the highlighted item),
  // then prevent the browser's default form-submission action.
  document.addEventListener("keydown", (ev) => {
    if (ev.key !== "Enter") return;
    const target = ev.target;
    if (!target || !target.closest) return;
    const box = target.closest("ui-combobox");
    if (!box) return;
    if (target.tagName === "INPUT" && target.closest("ui-combobox-input")) {
      ev.preventDefault();
    }
  }, false);

  // `<ui:combobox creatable>`: `create` only reports what was typed, so by default the text itself becomes
  // a chosen option, and submits as its own value. A page that saves it on the server first listens for
  // `create` and passes a promise to `event.detail.waitUntil()`, which leaves adding the option to the page.
  document.addEventListener("create", (ev) => {
    const box = ev.target;
    if (!box || !box.matches || !box.matches("ui-combobox[data-ui-creatable]") || !ev.detail) return;
    const text = String(ev.detail.value || "").trim();
    if (!text) return;
    let handled = false;
    const wait = ev.detail.waitUntil;
    ev.detail.waitUntil = (promise) => {
      handled = true;
      if (typeof wait === "function") wait(promise);
    };
    // The page's own listeners run after this capture-phase one.
    setTimeout(() => {
      const list = box.querySelector("ui-combobox-list");
      if (handled || !list) return;
      const known = Array.from(list.querySelectorAll("ui-combobox-item")).some((el) => el.getAttribute("value") === text);
      if (!known) {
        const item = document.createElement("ui-combobox-item");
        item.setAttribute("value", text);
        item.className = "ui-combobox-item";
        item.textContent = text;
        list.appendChild(item);
      }
      if (box.hasAttribute("multiple")) {
        const chosen = Array.isArray(box.value) ? box.value.map(String) : [];
        if (!chosen.includes(text)) box.value = [...chosen, text];
        box.query = "";
      } else {
        box.value = text;
        closeOverlay(box);
      }
      box.dispatchEvent(new Event("change", { bubbles: true }));
    }, 0);
  }, true);

  // The gaps between chips belong to the text box, like the padding of any input.
  document.addEventListener("click", (ev) => {
    const target = ev.target;
    if (!target || !target.matches || !target.matches(".ui-combobox-tokens")) return;
    const input = target.querySelector("ui-combobox-input > input");
    if (input && !input.disabled) input.focus();
  });

  // Remote JSON search for `<ui-combobox data-ui-src="...">`
  const timers = new WeakMap();
  const controllers = new WeakMap();
  document.addEventListener("input", (ev) => {
    const target = ev.target;
    if (!target || target.tagName !== "INPUT" || !target.closest) return;
    const box = target.closest("ui-combobox[data-ui-src]");
    if (!box || !target.closest("ui-combobox-input")) return;
    const src = box.getAttribute("data-ui-src") || "";
    const safeBase = safeSameOriginUrl(src);
    if (!safeBase) return;
    const list = box.querySelector("ui-combobox-list");
    if (!list) return;

    const prevTimer = timers.get(box);
    if (prevTimer) clearTimeout(prevTimer);
    const q = target.value || "";
    timers.set(box, setTimeout(() => {
      const prevCtrl = controllers.get(box);
      if (prevCtrl) prevCtrl.abort();
      const ctrl = typeof AbortController !== "undefined" ? new AbortController() : null;
      if (ctrl) controllers.set(box, ctrl);
      const sep = safeBase.includes("?") ? "&" : "?";
      const reqUrl = safeBase + sep + "q=" + encodeURIComponent(q);
      fetch(reqUrl, { credentials: "same-origin", signal: ctrl ? ctrl.signal : undefined })
        .then((r) => (r.ok ? r.json() : null))
        .then((data) => {
          if (!data || !Array.isArray(data.results)) return;
          for (const old of Array.from(list.querySelectorAll("ui-combobox-item[data-ui-remote]"))) {
            old.remove();
          }
          const existing = new Set(
            Array.from(list.querySelectorAll("ui-combobox-item")).map((el) => el.getAttribute("value"))
          );
          for (const row of data.results) {
            const val = String(row.id ?? row.value ?? "");
            const lbl = String(row.text ?? row.label ?? val);
            if (!val || existing.has(val)) continue;
            existing.add(val);
            const item = document.createElement("ui-combobox-item");
            item.setAttribute("value", val);
            item.setAttribute("data-ui-remote", "1");
            item.className = "ui-combobox-item";
            item.textContent = lbl;
            list.appendChild(item);
          }
        })
        .catch(() => {});
    }, 150));
  }, true);
}

if (typeof document !== "undefined") {
  const boot = () => {
    wireNavigation();
    wireInputGroups();
    wireSubmitLoading();
    wireComboboxEnhancements();
    const runInitial = () => {
      setTimeout(() => hydrateToasts(document), 0);
    };
    if (typeof customElements !== "undefined" && customElements.whenDefined) {
      customElements.whenDefined("ui-toast-region").then(runInitial);
    } else {
      runInitial();
    }
    if (typeof MutationObserver !== "undefined" && document.body) {
      const obs = new MutationObserver((mutations) => {
        for (const m of mutations) {
          for (const node of m.addedNodes) {
            if (node.nodeType === 1) hydrateToasts(node);
          }
        }
      });
      obs.observe(document.body, { childList: true, subtree: true });
    }
  };
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", boot, { once: true });
  } else {
    boot();
  }
}
EOF

./node_modules/.bin/esbuild entry.js \
  --bundle \
  --format=iife \
  --target=es2022 \
  --minify \
  --outfile=ui.js

node - "$TMP/ui.js" "$OUT" "$UISDK_VERSION" "$ESBUILD_VERSION" <<'NODE'
const fs = require("fs");
const [jsPath, outPath, version, esbuildVersion] = process.argv.slice(2);
const js = fs.readFileSync(jsPath, "utf8");

function escapeBlood(s) {
  let out = '"';
  for (let i = 0; i < s.length; i++) {
    const ch = s[i];
    if (ch === "\\") out += "\\\\";
    else if (ch === '"') out += '\\"';
    else if (ch === "$") out += "$$";
    else if (ch === "\n") out += "\\n";
    else if (ch === "\r") out += "\\r";
    else if (ch === "\t") out += "\\t";
    else out += ch;
  }
  out += '"';
  return out;
}

const header = `// Generated by scripts/vendor-ui-sdk.sh from @ui-sdk/web@${version} and @ui-sdk/core@${version}
// (bundled with esbuild@${esbuildVersion}). Do not hand-edit.
//
// Third-Party Notice:
// @ui-sdk/web and @ui-sdk/core are licensed under the Apache License, Version 2.0
// (https://www.apache.org/licenses/LICENSE-2.0).
namespace djugular.ui

/// Pinned \`@ui-sdk/web\` version bundled into \`ui/ui.js\`.
pub const UI_SDK_VERSION: str = "${version}"

/// Self-contained, CSP-safe interactive Web Components runtime (\`ui/ui.js\`).
priv const UI_JS: str = ${escapeBlood(js)}
`;

fs.writeFileSync(outPath, header, "utf8");
console.log(`Wrote ${outPath} (${js.length} JS bytes, ${header.length} Blood bytes)`);
NODE
