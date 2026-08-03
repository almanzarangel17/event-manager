"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";

const links = [
  { href: "/dashboard", icon: "▦", label: "Panel" },
  { href: "/campaigns", icon: "◎", label: "Campañas" },
  { href: "/changes", icon: "⇄", label: "Solicitudes" },
  { href: "/notifications", icon: "•", label: "Notificaciones" },
  { href: "/catalog/companies", icon: "◇", label: "Clientes" },
];

export function AppNav({ canManage }: { canManage: boolean }) {
  const pathname = usePathname();
  const items = canManage
    ? [...links, { href: "/admin/users", icon: "⚙", label: "Administración" }]
    : links;

  return (
    <nav aria-label="Navegación principal" className="app-nav">
      {items.map((item) => {
        const active =
          pathname === item.href ||
          (item.href !== "/dashboard" && pathname.startsWith(item.href)) ||
          (item.href === "/catalog/companies" &&
            pathname.startsWith("/catalog"));
        return (
          <Link
            aria-current={active ? "page" : undefined}
            className="app-nav-link"
            data-active={active || undefined}
            href={item.href}
            key={item.href}
          >
            <span aria-hidden="true" className="app-nav-icon">
              {item.icon}
            </span>
            <span>{item.label}</span>
          </Link>
        );
      })}
    </nav>
  );
}
