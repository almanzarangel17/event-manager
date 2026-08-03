import Link from "next/link";

import { logout } from "@/app/(auth)/actions";
import { AppNav } from "@/components/app-nav";

type AppShellProps = {
  canManage: boolean;
  children: React.ReactNode;
  organizationName?: string | null;
  role: string;
};

export function AppShell({
  canManage,
  children,
  organizationName,
  role,
}: AppShellProps) {
  return (
    <div className="app-shell">
      <aside className="app-sidebar">
        <Link className="brand-lockup" href="/dashboard">
          <span aria-hidden="true" className="brand-mark">
            <span />
            <span />
            <span />
          </span>
          <span>
            <strong>Campaign</strong>
            <small>Control Studio</small>
          </span>
        </Link>

        <Link className="sidebar-primary-action" href="/campaigns/new">
          <span aria-hidden="true">＋</span>
          Nueva campaña
        </Link>

        <AppNav canManage={canManage} />

        <div className="sidebar-account">
          <span aria-hidden="true" className="account-avatar">
            {role.slice(0, 1).toUpperCase()}
          </span>
          <span className="min-w-0">
            <strong>{organizationName ?? "Organización activa"}</strong>
            <small>{role.replaceAll("_", " ")}</small>
          </span>
          <form action={logout}>
            <button
              aria-label="Cerrar sesión"
              className="logout-icon"
              type="submit"
            >
              ↗
            </button>
          </form>
        </div>
      </aside>

      <header className="app-mobile-header">
        <Link className="brand-lockup" href="/dashboard">
          <span aria-hidden="true" className="brand-mark">
            <span />
            <span />
            <span />
          </span>
          <strong>Campaign Control</strong>
        </Link>
        <Link className="mobile-create" href="/campaigns/new">
          ＋ Nueva
        </Link>
      </header>

      <div className="mobile-nav-wrap">
        <AppNav canManage={canManage} />
      </div>

      <div className="app-content">{children}</div>
    </div>
  );
}
