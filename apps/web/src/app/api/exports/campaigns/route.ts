import { NextRequest, NextResponse } from "next/server";
import { z } from "zod";

import { requireCampaignContext } from "@/modules/campaigns/service";
import { createCsv, type CsvValue } from "@/modules/reporting/csv";
import { consumeRateLimit } from "@/modules/security/rate-limit";
import { requestId as resolveRequestId } from "@/modules/security/request-context";

const filtersSchema = z.object({
  company: z.string().uuid().optional(),
  status: z
    .enum([
      "draft",
      "pending_approval",
      "approved",
      "scheduled",
      "active",
      "paused",
      "completed",
      "archived",
    ])
    .optional(),
});

export async function GET(request: NextRequest) {
  const requestId = resolveRequestId(request.headers.get("x-request-id"));
  const parsed = filtersSchema.safeParse({
    company: request.nextUrl.searchParams.get("company") || undefined,
    status: request.nextUrl.searchParams.get("status") || undefined,
  });

  if (!parsed.success) {
    return NextResponse.json(
      { error: "invalid_filters", requestId },
      { status: 400, headers: { "X-Request-Id": requestId } },
    );
  }

  const context = await requireCampaignContext();
  const rateLimit = await consumeRateLimit({
    identifier: context.userId,
    operation: "export.campaigns",
    requestId,
    scope: "identity",
  });
  if (!rateLimit.allowed) {
    return NextResponse.json(
      { error: "rate_limited", requestId },
      {
        status: 429,
        headers: {
          "Retry-After": String(rateLimit.retryAfterSeconds),
          "X-RateLimit-Limit": String(rateLimit.limit),
          "X-RateLimit-Remaining": "0",
          "X-Request-Id": requestId,
        },
      },
    );
  }
  let query = context.supabase
    .from("campaign_operational_dashboard")
    .select(
      "company_id, code, name, status, currency, budget, spend, start_date, end_date, open_tasks, pending_requests",
    )
    .order("code", { ascending: true })
    .limit(1000);

  if (parsed.data.company) query = query.eq("company_id", parsed.data.company);
  if (parsed.data.status) query = query.eq("status", parsed.data.status);

  const { data, error } = await query;
  if (error) {
    console.error(
      JSON.stringify({
        event: "campaign_export_failed",
        requestId,
        code: error.code,
      }),
    );
    return NextResponse.json(
      { error: "export_failed", requestId },
      { status: 500, headers: { "X-Request-Id": requestId } },
    );
  }

  const metadata: CsvValue[][] = [
    ["Generado UTC", new Date().toISOString()],
    ["Zona horaria organización", context.organizationTimezone],
    ["Filtro estado", parsed.data.status ?? "todos"],
    ["Filtro empresa", parsed.data.company ?? "todas"],
    [],
  ];
  const headers: CsvValue[] = [
    "Código",
    "Nombre",
    "Estado",
    "Moneda",
    "Presupuesto",
    "Gasto",
    "Inicio",
    "Fin",
    "Tareas abiertas",
    "Solicitudes pendientes",
  ];
  const rows: CsvValue[][] = (data ?? []).map((campaign) => [
    campaign.code,
    campaign.name,
    campaign.status,
    campaign.currency,
    campaign.budget,
    campaign.spend,
    campaign.start_date,
    campaign.end_date,
    campaign.open_tasks,
    campaign.pending_requests,
  ]);

  return new NextResponse(createCsv([...metadata, headers, ...rows]), {
    headers: {
      "Cache-Control": "private, no-store",
      "Content-Disposition": `attachment; filename="campanas-${new Date()
        .toISOString()
        .slice(0, 10)}.csv"`,
      "Content-Type": "text/csv; charset=utf-8",
      "X-Content-Type-Options": "nosniff",
      "X-Request-Id": requestId,
    },
  });
}
