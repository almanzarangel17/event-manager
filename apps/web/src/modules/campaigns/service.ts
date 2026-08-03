import "server-only";

import { requireCatalogContext } from "@/modules/catalog/service";

export async function requireCampaignContext() {
  return requireCatalogContext();
}

export function campaignMutationError(code: string | undefined) {
  if (code === "40001") return "conflict";
  if (code === "22023" || code === "23514") return "invalid_relation";
  if (code === "42501") return "forbidden";
  return "operation_failed";
}
