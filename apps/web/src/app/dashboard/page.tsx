import Link from "next/link";

import { requireCampaignContext } from "@/modules/campaigns/service";

export default async function DashboardPage() {
  const context = await requireCampaignContext();
  const [{ data: campaigns }, { data: myWork }] = await Promise.all([
    context.supabase
      .from("campaign_operational_dashboard")
      .select(
        "id, code, name, status, currency, budget, spend, open_tasks, pending_requests",
      )
      .order("code", { ascending: true })
      .limit(100),
    context.supabase
      .from("my_work_items")
      .select("id, work_type, title, status, priority, due_at, href")
      .order("due_at", { ascending: true, nullsFirst: false })
      .limit(8),
  ]);
  const totals = new Map<string, { budget: number; spend: number }>();
  for (const campaign of campaigns ?? []) {
    const current = totals.get(campaign.currency) ?? { budget: 0, spend: 0 };
    current.budget += Number(campaign.budget);
    current.spend += Number(campaign.spend);
    totals.set(campaign.currency, current);
  }
  const budgets = [...totals.entries()].map(([currency, amount]) => ({
    currency,
    ...amount,
  }));
  const pendingTasks =
    myWork?.filter((item) => item.work_type === "task").length ?? 0;
  const pendingApprovals =
    myWork?.filter((item) => item.work_type === "approval").length ?? 0;
  const active =
    campaigns?.filter((item) => item.status === "active").length ?? 0;
  const inReview =
    campaigns?.filter((item) =>
      ["pending_approval", "approved", "scheduled"].includes(item.status),
    ).length ?? 0;
  const completed =
    campaigns?.filter((item) => ["completed", "archived"].includes(item.status))
      .length ?? 0;
  const recent = campaigns?.slice(0, 4) ?? [];

  return (
    <main>
      <header className="dashboard-heading">
        <div>
          <p className="eyebrow">Resumen operativo</p>
          <h1>Todo el trabajo, en contexto.</h1>
          <p>Campañas, presupuesto y decisiones dentro de tu alcance actual.</p>
        </div>
        <div className="heading-actions">
          <Link className="quiet-action" href="/changes">
            Revisar solicitudes
          </Link>
          <a className="quiet-action" href="/api/exports/campaigns">
            Exportar CSV
          </a>
          <Link className="primary-action" href="/campaigns/new">
            ＋ Nueva campaña
          </Link>
        </div>
      </header>

      <section aria-label="Indicadores principales" className="dashboard-bento">
        <article className="status-panel floating-panel">
          <div className="panel-heading">
            <div>
              <p className="eyebrow">Portafolio</p>
              <h2>Estado de campañas</h2>
            </div>
            <Link href="/campaigns">Ver todas →</Link>
          </div>
          <div className="status-grid">
            <Metric
              accent="blue"
              hint="En ejecución"
              label="Activas"
              value={active}
            />
            <Metric
              accent="slate"
              hint="Revisión o programación"
              label="En proceso"
              value={inReview}
            />
            <Metric
              accent="orange"
              hint="Completadas o archivadas"
              label="Finalizadas"
              value={completed}
            />
          </div>
        </article>

        <article className="budget-panel floating-panel">
          <div className="panel-heading">
            <div>
              <p className="eyebrow">Control monetario</p>
              <h2>Presupuesto</h2>
            </div>
            <span aria-hidden="true" className="panel-symbol">
              ◒
            </span>
          </div>
          <div className="budget-list">
            {budgets.map((budget, index) => (
              <div className="budget-row" key={budget.currency}>
                <div>
                  <span>{budget.currency}</span>
                  <strong>
                    {budget.budget.toLocaleString("es-DO", {
                      maximumFractionDigits: 2,
                      minimumFractionDigits: 2,
                    })}
                  </strong>
                  <small>
                    Gastado:{" "}
                    {budget.spend.toLocaleString("es-DO", {
                      maximumFractionDigits: 2,
                      minimumFractionDigits: 2,
                    })}
                  </small>
                </div>
                <div className="budget-track">
                  <span
                    data-tone={index % 2 ? "secondary" : "primary"}
                    style={{
                      width: `${Math.max(24, 82 - index * 23)}%`,
                    }}
                  />
                </div>
              </div>
            ))}
            {!budgets.length ? (
              <p className="empty-copy">
                Los subtotales aparecerán al registrar campañas.
              </p>
            ) : null}
          </div>
        </article>

        <article className="work-panel floating-panel">
          <div className="panel-heading">
            <div>
              <p className="eyebrow">Mi trabajo</p>
              <h2>Atención requerida</h2>
            </div>
          </div>
          <div className="attention-list">
            <Link
              href={
                myWork?.find((item) => item.work_type === "task")?.href ??
                "/campaigns"
              }
            >
              <span className="attention-icon blue">✓</span>
              <span>
                <strong>{pendingTasks} tareas pendientes</strong>
                <small>Asignadas directamente a ti</small>
              </span>
              <b>→</b>
            </Link>
            <Link
              href={
                myWork?.find((item) => item.work_type === "approval")?.href ??
                "/changes"
              }
            >
              <span className="attention-icon orange">⇄</span>
              <span>
                <strong>{pendingApprovals} aprobaciones</strong>
                <small>Esperando tu decisión</small>
              </span>
              <b>→</b>
            </Link>
          </div>
        </article>

        <article className="recent-panel floating-panel">
          <div className="panel-heading">
            <div>
              <p className="eyebrow">Actividad reciente</p>
              <h2>Campañas actualizadas</h2>
            </div>
            <Link href="/campaigns">Abrir portafolio →</Link>
          </div>
          <div className="recent-list">
            {recent.map((campaign) => (
              <Link href={`/campaigns/${campaign.id}`} key={campaign.id}>
                <span className="campaign-monogram">
                  {campaign.name.slice(0, 1).toUpperCase()}
                </span>
                <span>
                  <strong>{campaign.name}</strong>
                  <small>{campaign.code}</small>
                </span>
                <span className="recent-budget">
                  <strong>
                    {Number(campaign.budget).toLocaleString("es-DO")}
                  </strong>
                  <small>{campaign.currency}</small>
                </span>
                <em>{campaign.status.replaceAll("_", " ")}</em>
              </Link>
            ))}
            {!recent.length ? (
              <p className="empty-copy">
                Todavía no hay campañas visibles en tu alcance.
              </p>
            ) : null}
          </div>
        </article>
      </section>
    </main>
  );
}

function Metric({
  accent,
  hint,
  label,
  value,
}: {
  accent: "blue" | "orange" | "slate";
  hint: string;
  label: string;
  value: number;
}) {
  return (
    <div className="metric-piece" data-accent={accent}>
      <div>
        <span className="metric-dot" />
        <strong>{label}</strong>
      </div>
      <b>{value}</b>
      <small>{hint}</small>
    </div>
  );
}
