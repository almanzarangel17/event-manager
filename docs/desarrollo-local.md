# Desarrollo local

## Requisitos

- Node.js 24 o superior.
- npm 11 o superior.
- Docker Desktop para ejecutar Supabase local.
- Supabase CLI mediante `npx supabase`.

## Aplicación web

1. Copiar `apps/web/.env.example` a `apps/web/.env.local`.
2. Sustituir los valores de ejemplo con la salida de `npx supabase status`.
3. Desde `apps/web`, ejecutar `npm install`.
4. Ejecutar `npm run dev` y abrir `http://localhost:3000`.

Antes de compartir cambios se deben ejecutar:

```text
npm run format:check
npm run lint
npm run typecheck
npm test
npm run test:e2e
npm run security:audit
npm run build
npm run security:client-secrets
```

La suite end-to-end necesita Supabase local y Chromium de Playwright
(`npx playwright install chromium`).

## Supabase

Desde la raíz del repositorio:

```text
npx supabase start
npx supabase db reset
npx supabase status
```

`supabase start` requiere Docker. Las migraciones versionadas son la fuente de verdad; no se deben realizar cambios manuales solo en el panel remoto.

## Política de secretos

- Nunca confirmar `.env`, `.env.local`, tokens, cookies, claves privadas o credenciales.
- Solo URL y clave publicable pueden utilizar el prefijo `NEXT_PUBLIC_`.
- `SUPABASE_SERVICE_ROLE_KEY` es exclusiva del servidor y no debe importarse desde componentes cliente.
- Desarrollo, staging y producción usan proyectos y secretos diferentes.
- Las cuentas y secretos de producción pertenecen a la empresa.
- Una exposición real o sospechada exige revocar y rotar la credencial, revisar auditoría y documentar el incidente.

## Entornos

| Entorno    | Datos        | Proyecto Supabase    | Uso                  |
| ---------- | ------------ | -------------------- | -------------------- |
| Local      | Sintéticos   | Contenedores locales | Desarrollo y pruebas |
| Staging    | Anonimizados | Proyecto separado    | Aceptación y ensayos |
| Producción | Reales       | Proyecto separado    | Operación            |

Las migraciones pasan primero por local y CI, después staging y finalmente producción. Nunca se copia una base de producción sin anonimización.
