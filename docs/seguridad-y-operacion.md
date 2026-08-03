# Seguridad y operación

## Controles implementados

- PostgreSQL RLS es la barrera final de autorización. Las vistas de panel,
  trabajo personal y métricas operativas usan `security_invoker`.
- La auditoría es append-only, conserva organización, actor, acción, entidad,
  resultado, `request_id`, fecha UTC y cambios filtrados. Su retención inicial
  es de 24 meses.
- Cada petición recibe `X-Request-Id`. Los errores HTTP públicos usan códigos
  estables y no exponen detalles internos.
- Las mutaciones validan su origen; las cookies de Supabase usan las opciones
  seguras del SDK. CSP, HSTS en producción, `nosniff`, `DENY`, política de
  referencia y permisos mínimos se envían en todas las rutas.
- Los listados están acotados a 100 elementos y las exportaciones a 1,000.
  Las cargas admiten como máximo 25 MiB y el cuerpo de Server Actions, 26 MiB.
- Los contadores de abuso viven en PostgreSQL y son compartidos entre
  instancias. Los identificadores se almacenan como HMAC SHA-256, no como IP o
  correo en claro.

## Límites iniciales

| Operación        | Clave     |                       Límite |
| ---------------- | --------- | ---------------------------: |
| Inicio de sesión | IP        |                  10 / 15 min |
| Recuperación     | IP        |                     5 / hora |
| Invitaciones     | identidad |                    10 / hora |
| Lecturas         | identidad |                    120 / min |
| Mutaciones       | identidad |                     30 / min |
| Exportaciones    | identidad |                     5 / hora |
| Cargas           | identidad | 20 archivos y 250 MiB / hora |

Se cambian en `rate_limit_rules`; no se despliega código para ajustar valores.
Al excederlos, la capa HTTP responde `429`, `Retry-After`,
`X-RateLimit-Limit` y `X-RateLimit-Remaining` antes del efecto de negocio.

## Observabilidad y alertas

`operational_events` registra solo contexto seguro y
`operational_metrics` agrupa conteos y p95 por hora. El tablero del proveedor
debe alertar por:

- cualquier aumento sostenido de autenticación fallida o respuestas 429;
- denegaciones de autorización/RLS por encima de la línea base;
- fallos de carga, escaneo o descarga;
- aprobaciones pendientes vencidas o conflictos al aplicar;
- tasa de error de aplicación superior a 2% durante 5 minutos;
- p95 superior a 2 segundos durante 10 minutos.

Los logs nunca deben contener contraseña, token, cookie, cabecera
`Authorization`, binarios ni claves. Para investigar, correlacionar por
`request_id`.

## Antivirus y cuarentena

Se seleccionó ClamAV mediante su imagen oficial `clamav/clamav:stable`. Iniciar
localmente con `docker compose -f compose.antivirus.yml up -d` y ejecutar el
worker con `npm run antivirus:scan` desde `apps/web`.

El worker usa el protocolo `INSTREAM`, procesa lotes de 10 objetos privados y
solo cambia el estado a `clean` o `rejected` mediante un RPC exclusivo de
`service_role`. Una caída, timeout o respuesta desconocida deja el archivo en
cuarentena; nunca se libera por defecto. Producción debe ejecutar este worker
en una red privada, actualizar firmas automáticamente y alertar por archivos
atascados o errores.

## Respuesta a incidentes

1. Confirmar el incidente y asignar severidad; no copiar secretos a tickets.
2. Contener: suspender membresías afectadas, reducir límites o deshabilitar la
   operación sin destruir evidencia.
3. Preservar auditoría, métricas, `request_id`, hora UTC y versión desplegada.
4. Rotar primero la credencial comprometida y luego revocar la anterior:
   `service_role`, claves del almacén de límites, SMTP, hosting y dominio.
5. Verificar RLS, sesiones activas, objetos firmados y cambios administrativos.
6. Restaurar desde respaldo verificado si existe corrupción y validar
   integridad antes de reabrir.
7. Comunicar a los responsables definidos y documentar causa, alcance,
   cronología y acciones preventivas.

No se deben editar o borrar eventos de auditoría. Una corrección se registra
como un evento nuevo.

## Rotación y mantenimiento

- Rotar secretos cada 90 días y de inmediato ante sospecha de exposición.
- Revisar membresías, alcances y MFA mensualmente.
- Ejecutar semanalmente `npm run security:audit`; el CI bloquea vulnerabilidades
  altas o críticas y escanea el bundle del navegador después de compilar.
- Eliminar ventanas de rate limit vencidas diariamente.
- Revisar crecimiento de auditoría y objetos mensualmente, respetando la
  retención aprobada.
- Probar restauración al menos trimestralmente y antes de cada salida mayor.

## Respaldo y restauración

`scripts/backup-and-verify-local.ps1` crea un dump binario de PostgreSQL,
respalda el volumen de objetos, restaura la base en una base temporal aislada y
compara SHA-256 de los objetos restaurados. La evidencia se guarda bajo
`artifacts/backups/<fecha>/verification.json`. En staging/producción se programa
el equivalente diario con cifrado, retención fuera de la cuenta primaria y una
prueba trimestral; no se considera listo si el RPO/RTO sigue pendiente.
