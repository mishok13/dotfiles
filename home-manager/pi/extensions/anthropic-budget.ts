import type {
  ExtensionAPI,
  ExtensionContext,
} from "@earendil-works/pi-coding-agent";

type Model = NonNullable<ExtensionContext["model"]>;

type ExtraUsage = {
  is_enabled: boolean;
  monthly_limit: number;
  used_credits: number;
  currency: string;
  decimal_places: number;
};

type Usage = {
  extra_usage: ExtraUsage | null;
};

const STATUS_KEY = "anthropic-budget";
const USAGE_URL = "https://api.anthropic.com/api/oauth/usage";
const MIN_INTERVAL = Temporal.Duration.from({ minutes: 1 });

const cache: { nextFetchAt: Temporal.Instant; text: string | null } = {
  nextFetchAt: Temporal.Instant.fromEpochMilliseconds(0),
  text: null,
};

const formatBudget = ({ extra_usage: extra }: Usage): string => {
  if (!extra?.is_enabled) return "off";
  const scale = 10 ** extra.decimal_places;
  const left = new Intl.NumberFormat("en", {
    style: "currency",
    currency: extra.currency,
    currencyDisplay: "narrowSymbol",
    minimumFractionDigits: extra.decimal_places,
    maximumFractionDigits: extra.decimal_places,
  }).format((extra.monthly_limit - extra.used_credits) / scale);
  return `${left}/${(extra.monthly_limit / scale).toFixed(extra.decimal_places)}`;
};

const fetchUsage = async (token: string): Promise<Usage> => {
  cache.nextFetchAt = Temporal.Now.instant().add(MIN_INTERVAL);
  const response = await fetch(USAGE_URL, {
    headers: {
      Authorization: `Bearer ${token}`,
      "anthropic-beta": "oauth-2025-04-20",
    },
  });
  const retryAfter = Temporal.Duration.from({
    seconds: Math.trunc(Number(response.headers.get("retry-after"))) || 0,
  });
  cache.nextFetchAt = Temporal.Now.instant().add(
    Temporal.Duration.compare(retryAfter, MIN_INTERVAL) > 0
      ? retryAfter
      : MIN_INTERVAL,
  );
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return (await response.json()) as Usage;
};

const refresh = async (
  ctx: ExtensionContext,
  model: Model | undefined,
): Promise<void> => {
  if (
    model?.provider !== "anthropic" ||
    !ctx.modelRegistry.isUsingOAuth(model)
  ) {
    ctx.ui.setStatus(STATUS_KEY, undefined);
    return;
  }
  const token = await ctx.modelRegistry.getApiKeyForProvider("anthropic");
  if (!token) {
    ctx.ui.setStatus(STATUS_KEY, undefined);
    return;
  }
  if (
    Temporal.Instant.compare(Temporal.Now.instant(), cache.nextFetchAt) >= 0
  ) {
    try {
      cache.text = formatBudget(await fetchUsage(token));
    } catch {
      cache.text ??= "error";
    }
  }
  ctx.ui.setStatus(STATUS_KEY, ctx.ui.theme.fg("dim", `claude: ${cache.text}`));
};

export default function (pi: ExtensionAPI) {
  pi.on("session_start", async (_event, ctx) => refresh(ctx, ctx.model));
  pi.on("model_select", async (event, ctx) => refresh(ctx, event.model));
  pi.on("agent_settled", async (_event, ctx) => refresh(ctx, ctx.model));
}
