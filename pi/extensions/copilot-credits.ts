import { readFile } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";
import type {
  ExtensionAPI,
  ExtensionContext,
} from "@earendil-works/pi-coding-agent";

type Quota = {
  entitlement: number;
  remaining: number;
  percent_remaining: number;
  credits_used: number;
  unlimited: boolean;
  overage_permitted: boolean;
};

type CopilotUser = {
  quota_reset_date: string;
  quota_snapshots: { premium_interactions: Quota };
};

const STATUS_KEY = "copilot-credits";
const PROVIDER = "github-copilot";

async function fetchQuota(): Promise<CopilotUser> {
  const auth = JSON.parse(
    await readFile(join(homedir(), ".pi/agent/auth.json"), "utf8"),
  );
  const res = await fetch("https://api.github.com/copilot_internal/user", {
    headers: {
      Authorization: `Bearer ${auth[PROVIDER].refresh}`,
      Accept: "application/json",
    },
  });
  if (!res.ok) throw new Error(`Copilot quota request failed: ${res.status}`);
  return res.json();
}

const fmt = (n: number) => Math.round(n).toLocaleString("en-US");

function daysLeft(date: string): number {
  return Temporal.Now.plainDateISO("UTC").until(date).days;
}

function workHoursTotal(date: Temporal.PlainDate): number {
  return (
    Array.from({ length: date.daysInMonth }, (x, i) =>
      date.with({ day: i + 1 }),
    ).filter((day) => day.dayOfWeek <= 5).length * 8
  );
}

// Number of work hours so far
function workHours(now: Temporal.PlainDateTime): number {
  let hoursToday = Math.min(now.hour - 9, 8);
  let remainingDays = Array.from({ length: now.daysInMonth }, (x, i) =>
    now.with({ day: i + 1 }),
  )
    .filter((d) => d.day < now.day)
    .filter((d) => d.dayOfWeek <= 5).length;
  return hoursToday + remainingDays * 8;
}

function projectedPercent(data: CopilotUser): number {
  const q = data.quota_snapshots.premium_interactions;
  const now = Temporal.Now.plainDateTimeISO("Europe/Amsterdam");
  return (
    ((q.credits_used / workHours(now)) *
      workHoursTotal(now.toPlainDate()) *
      100) /
    q.entitlement
  );
}

function projectionText(ctx: ExtensionContext, pct: number): string {
  const text = `↗ ${Math.round(pct)}%`;
  if (pct > 110) return ctx.ui.theme.fg("error", text);
  if (pct >= 100) return `\x1b[38;5;208m${text}\x1b[39m`;
  if (pct >= 90) return ctx.ui.theme.fg("warning", text);
  return text;
}

async function refresh(
  ctx: ExtensionContext,
  model = ctx.model,
): Promise<CopilotUser | undefined> {
  if (model?.provider !== PROVIDER || !ctx.modelRegistry.isUsingOAuth(model)) {
    ctx.ui.setStatus(STATUS_KEY, undefined);
    return undefined;
  }
  const data = await fetchQuota().catch((e: Error) => {
    ctx.ui.setStatus(
      STATUS_KEY,
      ctx.ui.theme.fg("error", `credits: ${e.message}`),
    );
    return undefined;
  });
  if (!data) return undefined;
  const q = data.quota_snapshots.premium_interactions;
  const text = `credits ${fmt(q.remaining)}/${fmt(q.entitlement)} (${Math.round(q.percent_remaining)}%) · ${projectionText(ctx, projectedPercent(data))} · resets in ${daysLeft(data.quota_reset_date)}d`;
  ctx.ui.setStatus(STATUS_KEY, text);
  return data;
}

export default function (pi: ExtensionAPI) {
  pi.on("session_start", async (_event, ctx) => {
    await refresh(ctx);
  });

  pi.on("model_select", async (event, ctx) => {
    await refresh(ctx, event.model);
  });

  pi.on("agent_settled", async (_event, ctx) => {
    await refresh(ctx);
  });

  pi.registerCommand("credits", {
    description: "Show GitHub Copilot credit usage",
    handler: async (_args, ctx) => {
      const data = await refresh(ctx);
      if (!data) return;
      const q = data.quota_snapshots.premium_interactions;
      const days = daysLeft(data.quota_reset_date);
      const hours =
        workHoursTotal(Temporal.Now.plainDateISO("Europe/Amsterdam")) -
        workHours(Temporal.Now.plainDateTimeISO("Europe/Amsterdam"));
      const lines = [
        `Used:      ${fmt(q.credits_used)} / ${fmt(q.entitlement)}`,
        `Remaining: ${fmt(q.remaining)} (${q.percent_remaining.toFixed(1)}%)`,
        `Resets:    ${data.quota_reset_date} (in ${days} days)`,
        `Budget:    ~${fmt(q.remaining / Math.max(hours, 1))} per hour (${hours} work hours left)`,
        `Projected: ${projectedPercent(data).toFixed(1)}% of budget by reset`,
        `Overage:   ${q.overage_permitted ? "allowed" : "not allowed"}`,
      ];
      ctx.ui.notify(lines.join("\n"), "info");
    },
  });
}
