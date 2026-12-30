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
import "@ui-sdk/web/drawer";
import "@ui-sdk/web/menu";
import "@ui-sdk/web/tabs";
import "@ui-sdk/web/popover";
import "@ui-sdk/web/combobox";
import "@ui-sdk/web/command";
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

function activateNavItem(item, skipNativeAnchor) {
  if (!item) return;
  const innerLink = item.querySelector ? item.querySelector("a[href]") : null;
  if (innerLink) {
    if (skipNativeAnchor) return;
    const dlg = item.closest ? item.closest("ui-dialog") : null;
    if (dlg && typeof dlg.close === "function") dlg.close();
    innerLink.click();
    return;
  }
  const href = item.getAttribute ? item.getAttribute("data-ui-href") || "" : "";
  const dest = safeSameOriginUrl(href);
  if (!dest) return;
  const dlg = item.closest ? item.closest("ui-dialog") : null;
  if (dlg && typeof dlg.close === "function") dlg.close();
  window.location.assign(dest);
}

function wireNavigation() {
  let clickedAnchor = null;
  document.addEventListener("pointerdown", (ev) => {
    clickedAnchor = ev.target && ev.target.closest ? ev.target.closest("a[href]") : null;
  }, true);
  document.addEventListener("click", () => {
    setTimeout(() => { clickedAnchor = null; }, 0);
  }, true);

  // @ui-sdk/web dispatches `select` (non-bubbling on UI-MENU-ITEM) and `action` (non-bubbling on UI-COMMAND).
  // Use capture phase so we observe them on document without interfering with stopPropagation or defaultPrevented.
  document.addEventListener("select", (ev) => {
    if (ev.defaultPrevented) return;
    const target = ev.target;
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

if (typeof document !== "undefined") {
  const boot = () => {
    wireNavigation();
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
