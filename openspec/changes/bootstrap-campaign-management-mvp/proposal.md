## Why

La empresa necesita controlar campañas, presupuestos y solicitudes de cambio con responsables, aprobaciones y trazabilidad verificable. Convertir la propuesta existente y los 18 supuestos provisionales en un MVP especificado evita que la implementación dependa de conversaciones informales y permite corregir decisiones sin perder el historial.

## What Changes

- Crear una aplicación web interna, accesible únicamente mediante invitación.
- Administrar empresas cliente, marcas, campañas y sus plataformas publicitarias.
- Separar el ciclo de vida de una campaña del ciclo de aprobación de una solicitud de cambio.
- Incorporar aprobaciones configurables, doble aprobación por riesgo y aplicación transaccional de cambios.
- Añadir tareas, comentarios, enlaces y archivos con límites y controles de acceso.
- Proveer panel operativo, captura manual de KPI, exportación CSV, notificaciones internas y auditoría.
- Aplicar autorización por rol y alcance mediante Supabase Row Level Security, controles de servidor, límites de peticiones y registro seguro.
- Documentar como provisionales los supuestos de descubrimiento en `docs/decisions/0001-supuestos-iniciales.md`.

## Capabilities

### New Capabilities

- `identity-and-access`: autenticación por invitación, membresías, roles, alcances, MFA privilegiado y sesiones seguras.
- `client-catalog`: administración de empresas cliente, marcas y plataformas bajo una organización.
- `campaign-management`: creación, edición, estados, presupuestos, KPI manuales, versionado y archivo de campañas.
- `change-approval-workflow`: solicitudes de cambio, campos propuestos, evaluación de riesgo, aprobaciones, rechazo, devolución y aplicación segura.
- `collaboration-and-files`: tareas, comentarios, menciones, enlaces y archivos controlados asociados a campañas y cambios.
- `reporting-and-notifications`: panel operativo, vistas personales, exportación CSV y notificaciones internas deduplicadas.
- `security-and-audit`: RLS, mínimo privilegio, auditoría inmutable, protección de API, rate limiting, trazabilidad y controles de datos.

### Modified Capabilities

Ninguna. Este repositorio todavía no contiene especificaciones funcionales publicadas.

## Impact

- Nueva aplicación Next.js/TypeScript.
- Nuevo proyecto Supabase con PostgreSQL, Auth y Storage.
- Migraciones SQL, políticas RLS, funciones transaccionales y datos semilla.
- Nuevas rutas web, acciones de servidor y contratos de validación.
- Pruebas unitarias, de integración, RLS y end-to-end para los flujos críticos.
- Configuración de CI, variables de entorno, observabilidad, respaldo y despliegue.
