import Link from "next/link";

import { markNotificationRead } from "@/app/notifications/actions";
import { requireCampaignContext } from "@/modules/campaigns/service";

export default async function NotificationsPage() {
  const { supabase } = await requireCampaignContext();
  const { data: notifications } = await supabase
    .from("notifications")
    .select("id, kind, title, body, href, read_at, created_at")
    .order("created_at", { ascending: false })
    .limit(100);

  return (
    <main>
      <header className="dashboard-heading">
        <div>
          <p className="eyebrow">Centro personal</p>
          <h1>Notificaciones</h1>
          <p>Asignaciones, menciones y decisiones dentro de tu alcance.</p>
        </div>
      </header>

      <section className="floating-panel notification-panel">
        <div className="notification-list">
          {notifications?.map((notification) => (
            <article
              className="notification-item"
              data-read={Boolean(notification.read_at) || undefined}
              key={notification.id}
            >
              <span aria-hidden="true" className="notification-dot" />
              <div>
                <Link href={notification.href}>
                  <strong>{notification.title}</strong>
                </Link>
                {notification.body ? <p>{notification.body}</p> : null}
                <small>
                  {new Date(notification.created_at).toLocaleString("es-DO")}
                </small>
              </div>
              {!notification.read_at ? (
                <form action={markNotificationRead}>
                  <input
                    name="notificationId"
                    type="hidden"
                    value={notification.id}
                  />
                  <button className="quiet-action" type="submit">
                    Marcar leída
                  </button>
                </form>
              ) : (
                <span className="read-label">Leída</span>
              )}
            </article>
          ))}
          {!notifications?.length ? (
            <p className="empty-copy">No tienes notificaciones todavía.</p>
          ) : null}
        </div>
      </section>
    </main>
  );
}
