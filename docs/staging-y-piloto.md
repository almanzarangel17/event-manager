# Staging y piloto

## Separación del entorno

Staging usa un proyecto Supabase, dominio, secretos y almacenamiento distintos
de producción. Se crea desde migraciones limpias; nunca se clona información
personal de la empresa. `.env.staging.example` enumera únicamente nombres y
valores ficticios.

Los datos piloto deben ser sintéticos o anonimizados de forma irreversible:
correos bajo `example.test`, nombres inventados, presupuestos perturbados y
archivos de prueba sin información de clientes. El encargado documenta origen,
fecha y método de anonimización.

## Criterios de aceptación trazables

| Área OpenSpec      | Evidencia requerida                                                      |
| ------------------ | ------------------------------------------------------------------------ |
| Identidad y acceso | invitación de un uso, MFA administrativo y matriz RLS negativa           |
| Catálogo           | altas, cambios y archivo lógico con auditoría                            |
| Campañas           | estados válidos, métricas fechadas y monedas separadas                   |
| Aprobaciones       | revisión inmutable, independencia, conflicto e idempotencia              |
| Colaboración       | tareas, menciones, enlaces HTTPS y descarga privada                      |
| Reportes           | panel sin datos ocultos, CSV neutralizado y avisos deduplicados          |
| Seguridad          | 429 con reintento, CSP/CSRF, bundle sin secretos y auditoría append-only |

La evidencia automática actual es `npm test`, `npm run test:e2e`,
`supabase test db`, `npm run build`, `npm run security:audit` y
`npm run security:client-secrets`.

## Salida del piloto

1. Cero defectos críticos o altos abiertos.
2. Restauración reciente verificada y responsables/RPO/RTO aprobados.
3. ClamAV saludable y ningún archivo en cuarentena vencida.
4. Alertas de autenticación, 429, autorización, almacenamiento y aprobaciones
   probadas.
5. Aprobación escrita del responsable de negocio sobre criterios y datos.
