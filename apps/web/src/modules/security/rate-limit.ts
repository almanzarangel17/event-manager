import "server-only";

import { createAdminClient } from "@/infrastructure/supabase/admin";
import { subjectHash } from "@/modules/security/request-context";

type RateLimitScope = "identity" | "ip";

export type RateLimitResult = {
  allowed: boolean;
  limit: number;
  remaining: number;
  retryAfterSeconds: number;
};

export async function consumeRateLimit({
  cost = 1,
  identifier,
  operation,
  requestId,
  scope,
}: {
  cost?: number;
  identifier: string;
  operation: string;
  requestId: string;
  scope: RateLimitScope;
}): Promise<RateLimitResult> {
  const pepper = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!pepper) throw new Error("Rate limit pepper is not configured");

  const admin = createAdminClient();
  const { data, error } = await admin.rpc("consume_rate_limit", {
    p_cost: cost,
    p_identifier_hash: subjectHash(identifier, pepper),
    p_operation: operation,
    p_request_id: requestId,
    p_scope: scope,
  });
  if (error || !data || typeof data !== "object") {
    throw new Error(`Rate limit unavailable: ${error?.code ?? "invalid_data"}`);
  }

  const result = data as Record<string, unknown>;
  return {
    allowed: result.allowed === true,
    limit: Number(result.limit),
    remaining: Number(result.remaining),
    retryAfterSeconds: Number(result.retry_after_seconds),
  };
}

export async function recordOperationalEvent({
  actorUserId = null,
  category,
  context = {},
  eventName,
  organizationId = null,
  requestId,
  result,
}: {
  actorUserId?: string | null;
  category:
    "application" | "approval" | "authentication" | "authorization" | "storage";
  context?: Record<string, unknown>;
  eventName: string;
  organizationId?: string | null;
  requestId: string;
  result: "denied" | "failure" | "success";
}) {
  const admin = createAdminClient();
  const { error } = await admin.rpc("record_operational_event", {
    p_actor_user_id: actorUserId,
    p_category: category,
    p_event_name: eventName,
    p_organization_id: organizationId,
    p_request_id: requestId,
    p_result: result,
    p_safe_context: context,
  });
  if (error) {
    throw new Error(`Operational event unavailable: ${error.code}`);
  }
}
