import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Container, Text } from "@earendil-works/pi-tui";

const COMPACT_KEY = Symbol.for("pi-compact-codemode.enabled");

type GlobalState = {
  [COMPACT_KEY]?: boolean;
};

const globalState = globalThis as unknown as GlobalState;
if (globalState[COMPACT_KEY] === undefined) {
  globalState[COMPACT_KEY] = true;
}

function countLines(code: string): number {
  const trimmed = code.replace(/\r/g, "").trimEnd();
  return trimmed ? trimmed.split("\n").length : 0;
}

function formatDuration(ms: number): string {
  return ms < 1000 ? Math.round(ms) + "ms" : (ms / 1000).toFixed(1) + "s";
}

export default function (pi: ExtensionAPI) {
  pi.registerToolRenderer((toolName, next) => {
    const base = next();
    if (toolName !== "codemode" || !base) {
      return base;
    }

    return {
      ...base,
      renderCall(args, theme, context) {
        if (!globalState[COMPACT_KEY] || context.expanded) {
          return base.renderCall ? base.renderCall(args, theme, context) : new Container();
        }

        const state = context.state as { startedAt?: number };
        if (state.startedAt === undefined) state.startedAt = Date.now();

        const component = context.lastComponent instanceof Container ? context.lastComponent : new Container();
        component.clear();

        const title = theme.fg("toolTitle", theme.bold("codemode"));
        const code = typeof args?.code === "string" ? args.code : null;
        if (code === null) {
          component.addChild(new Text(title + " " + theme.fg("error", "[invalid arg]"), 0, 0));
          return component;
        }

        const lines = countLines(code);
        const meta = lines > 0 ? " " + theme.fg("muted", "(" + lines + " lines hidden)") : "";
        component.addChild(new Text(title + meta, 0, 0));
        return component;
      },
      renderResult(result, options, theme, context) {
        if (!globalState[COMPACT_KEY] || options.expanded) {
          return base.renderResult ? base.renderResult(result, options, theme, context) : new Container();
        }

        const component = context.lastComponent instanceof Container ? context.lastComponent : new Container();
        component.clear();

        const details = result.details as { calls?: Array<{ name?: string; status?: string; durationMs?: number; cost?: number }> } | undefined;
        const calls = details?.calls ?? [];
        const isErr = Boolean(context.isError);

        const parts: string[] = [];
        const icon = options.isPartial
          ? theme.fg("warning", "…")
          : isErr
            ? theme.fg("error", "✗")
            : theme.fg("success", "✓");

        if (calls.length > 0) {
          const names = Array.from(new Set(calls.map((c) => c.name).filter(Boolean))).join(", ");
          const errCount = calls.filter((c) => c.status === "error").length;
          const label = calls.length + (calls.length === 1 ? " call" : " calls") + (names ? " (" + names + ")" : "");
          parts.push(theme.fg(isErr || errCount > 0 ? "error" : "muted", label));
          if (errCount > 0) parts.push(theme.fg("error", errCount + " failed"));
        } else {
          parts.push(theme.fg(isErr ? "error" : "muted", options.isPartial ? "running" : isErr ? "failed" : "done"));
        }

        const state = context.state as { startedAt?: number };
        if (!options.isPartial && state.startedAt !== undefined) {
          parts.push(theme.fg("dim", formatDuration(Date.now() - state.startedAt)));
        }

        const cost = calls.reduce((sum, c) => sum + (c.cost ?? 0), 0);
        if (cost > 0) {
          parts.push(theme.fg("dim", "$" + (cost >= 0.01 ? cost.toFixed(2) : cost.toPrecision(2))));
        }

        component.addChild(new Text(icon + " " + parts.join(" · "), 0, 0));
        return component;
      },
    };
  });

  pi.registerCommand("codemode-view", {
    description: "Toggle compact codemode view: /codemode-view [compact|full|status]",
    handler: async (args, ctx) => {
      const mode = args.trim().toLowerCase();
      if (mode === "compact" || mode === "on") {
        globalState[COMPACT_KEY] = true;
      } else if (mode === "full" || mode === "off") {
        globalState[COMPACT_KEY] = false;
      } else if (mode === "" || mode === "status") {
        ctx.ui.notify("Codemode view: " + (globalState[COMPACT_KEY] ? "compact" : "full"), "info");
        return;
      } else {
        ctx.ui.notify("Usage: /codemode-view [compact|full|status]", "warning");
        return;
      }
      ctx.ui.notify("Codemode view: " + (globalState[COMPACT_KEY] ? "compact" : "full") + " (applies on next render)", "info");
    },
  });
}
