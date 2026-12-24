import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Markdown } from "@earendil-works/pi-tui";

const ORIGINAL_KEY = Symbol.for("pi-borderless-tables.originalRenderTable");
const ENABLED_KEY = Symbol.for("pi-borderless-tables.enabled");

type RenderTableFn = (
  token: unknown,
  availableWidth: number,
  nextTokenType: string | undefined,
  styleContext: unknown,
) => string[];

type PatchedProto = {
  [ORIGINAL_KEY]?: RenderTableFn;
  renderTable: RenderTableFn;
};

type GlobalState = {
  [ENABLED_KEY]?: boolean;
};

const globalState = globalThis as unknown as GlobalState;
if (globalState[ENABLED_KEY] === undefined) {
  globalState[ENABLED_KEY] = true;
}

function stripTableBorders(lines: string[], styleRule: (rule: string) => string): string[] {
  // Guard: skip transform if output is not a box-drawn table (e.g. narrow-terminal raw fallback).
  if (lines.length < 3 || !lines[0].startsWith("┌─") || !lines[0].endsWith("─┐")) {
    return lines;
  }

  const out: string[] = [];
  let seenHeaderRule = false;

  for (const line of lines) {
    if ((line.startsWith("┌─") && line.endsWith("─┐")) || (line.startsWith("└─") && line.endsWith("─┘"))) {
      continue;
    }

    if (line.startsWith("├─") && line.endsWith("─┤")) {
      if (!seenHeaderRule) {
        seenHeaderRule = true;
        out.push(styleRule(line.slice(2, -2)));
      }
      continue;
    }

    if (line.startsWith("│ ") && line.endsWith(" │")) {
      out.push(line.slice(2, -2));
      continue;
    }

    out.push(line);
  }

  return out;
}

export default function (pi: ExtensionAPI) {
  const proto = Markdown.prototype as unknown as PatchedProto;

  if (!proto[ORIGINAL_KEY]) {
    proto[ORIGINAL_KEY] = proto.renderTable;
  }
  const original = proto[ORIGINAL_KEY];

  proto.renderTable = function (
    this: { theme?: { hr?: (s: string) => string } },
    token,
    availableWidth,
    nextTokenType,
    styleContext,
  ) {
    const lines = original.call(this, token, availableWidth, nextTokenType, styleContext);
    if (!globalState[ENABLED_KEY]) {
      return lines;
    }
    const styleRule = typeof this.theme?.hr === "function" ? (s: string) => this.theme!.hr!(s) : (s: string) => s;
    return stripTableBorders(lines, styleRule);
  };

  pi.on("session_shutdown", () => {
    if (proto[ORIGINAL_KEY]) {
      proto.renderTable = proto[ORIGINAL_KEY];
      delete proto[ORIGINAL_KEY];
    }
  });

  pi.registerCommand("tables", {
    description: "Toggle borderless markdown tables: /tables [on|off|status]",
    handler: async (args, ctx) => {
      const mode = args.trim().toLowerCase();
      if (mode === "on") {
        globalState[ENABLED_KEY] = true;
      } else if (mode === "off") {
        globalState[ENABLED_KEY] = false;
      } else if (mode === "" || mode === "status") {
        ctx.ui.notify("Borderless tables: " + (globalState[ENABLED_KEY] ? "ON" : "OFF"), "info");
        return;
      } else {
        ctx.ui.notify("Usage: /tables [on|off|status]", "warning");
        return;
      }
      ctx.ui.notify("Borderless tables: " + (globalState[ENABLED_KEY] ? "ON" : "OFF") + " (applies on next render)", "info");
    },
  });
}
