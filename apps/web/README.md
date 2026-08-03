# Campaign Control Studio

Aplicación interna para catálogo de clientes, campañas, métricas, colaboración,
solicitudes de cambio, aprobaciones, reportes, notificaciones e importación
piloto.

## Inicio local

1. Iniciar Docker Desktop.
2. Desde la raíz: `npx supabase start` y `npx supabase db reset`.
3. Copiar `.env.example` a `.env.local` y completar los valores de
   `npx supabase status`.
4. En esta carpeta: `npm install` y `npm run dev`.
5. Abrir `http://localhost:3000`.

Las cuentas sintéticas y la contraseña local están documentadas en
`supabase/seed.sql`; nunca se usan en producción.

## Verificación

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

ClamAV se inicia desde la raíz con
`docker compose -f compose.antivirus.yml up -d`. Después se verifican sus
firmas con `npm run antivirus:verify` y se procesa la cuarentena con
`npm run antivirus:scan`.

La operación, los límites y los procedimientos están en `docs/`.
