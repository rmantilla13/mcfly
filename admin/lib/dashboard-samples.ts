// Made-up widgets for the builder's thumbnails: what each part looks like on
// a board, before any feed is read. The real preview is the database's own.

import type { DashboardPart } from "./dashboard-sources.ts";
import type { Widget } from "./types.ts";

const UP = [12, 13, 12, 14, 15, 14, 16, 18, 17, 19, 21, 22];
const tile = (label: string, value: number, delta_pct: number, unit = "USD"): Widget => ({ type: "metric", label, value, unit, delta_pct });
const chart = (label: string): Widget => ({ type: "chart", label, points: UP });
const list = (title: string, items: string[]): Widget => ({ type: "list", title, items });

export function sampleWidgets(part: DashboardPart): Widget[] {
  switch (part.from) {
    case "quotes":
      return part.show === "chart" ? [chart("NVDA")] : [tile("AAPL", 228, 0.8), tile("MSFT", 431, -0.3)];
    case "metrics":
      return part.show === "chart" ? [chart("Sales")] : [tile("Sales today", 4280, 12.5), tile("Steps", 6420, -8, "")];
    case "projects":
      return part.show === "list"
        ? [list(part.title ?? "Projects", ["Website: pick the photos", "App: send to review"])]
        : [{ type: "progress", label: "Website", value: 70, max: 100 }];
    case "calendar":
      return [list("Calendar", ["9:30 AM Standup", "3:30 PM Review", "7:00 PM Dinner"])];
    case "todos":
      return [list(part.kind === "reminder" ? "Reminders" : "Todos", ["Call the bank", "Renew the passport"])];
    case "news":
      return [list("News", ["Chips lead the market higher", "A new model is out today"])];
    case "brief":
      return [{ type: "text", title: "Morning brief", body: "Two meetings today, and one project needs you. Markets are up." }];
    case "agents":
      return [
        { type: "status", label: "Grok", state: "ok", detail: "Now" },
        { type: "status", label: "Desk", state: "ok", detail: "4 min" },
      ];
    case "note":
      return [{ type: "text", title: "Note", body: "Words of your own." }];
  }
}
