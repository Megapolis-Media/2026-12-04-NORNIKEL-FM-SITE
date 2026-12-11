import './assets/vendor/megapolis-support/v1.4.0.js?rev=abort-compat'
import { supportColors } from './support-colors.js'

const floatingLayout = new CSSStyleSheet()
floatingLayout.replaceSync(`
  :host {
    --green: var(--support-widget-accent);
  }

  .launcher, .chat-head { color: var(--support-widget-text); }
  .primary { background: #0078ba; color: #fff; }
  .text-action { color: var(--support-widget-ink); }
  :focus-visible { outline-color: var(--support-widget-ink); }

  @supports (color: color-mix(in srgb, black, white)) {
    .message.visitor, .recovery {
      background: color-mix(in srgb, var(--green) 16%, white);
      border-color: color-mix(in srgb, var(--green) 40%, white);
    }
  }

  .widget {
    --edge: 24px;
    --side: max(var(--edge), env(safe-area-inset-right));
    --bottom: max(var(--edge), env(safe-area-inset-bottom));
    --top: max(12px, env(safe-area-inset-top));
    --size: 52px;
    --gap: 12px;
    position: fixed;
    inset-inline-end: var(--side);
    bottom: var(--bottom);
    width: min(404px, calc(100% - var(--side) - max(var(--edge), env(safe-area-inset-left))));
    gap: var(--gap);
  }

  .launcher,
  .widget:has(.chat-panel--thread) .launcher {
    display: inline-flex;
    justify-content: center;
    width: var(--size);
    height: var(--size);
    min-height: var(--size);
    padding: 0;
    gap: 0;
    border-radius: 50%;
  }

  /* Keep the native accessible name while making the shared label icon-only. */
  .launcher { font-size: 0; }
  .launcher .chat-icon { color: #fff; }

  .launcher:focus-visible {
    outline: 2px solid white;
    outline-offset: 3px;
    box-shadow: 0 0 0 6px var(--support-widget-ink);
  }

  .chat-panel, .chat-panel--thread {
    max-height: calc(100dvh - var(--top) - var(--bottom) - var(--size) - var(--gap));
  }

  @media (max-width: 600px), (max-height: 420px) {
    .widget { --edge: 12px; }
  }
`)

export function mountSupport(widget) {
  const { accent, text, ink } = supportColors(widget)
  widget.style.setProperty('--support-widget-accent', accent)
  widget.style.setProperty('--support-widget-text', text)
  widget.style.setProperty('--support-widget-ink', ink)
  widget.shadowRoot.adoptedStyleSheets = [...widget.shadowRoot.adoptedStyleSheets, floatingLayout]
  widget.hidden = false
}
