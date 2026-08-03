# Preparación de producción

## Decisiones pendientes de la empresa

Estas decisiones no pueden sustituirse por supuestos técnicos. La salida queda
bloqueada hasta registrar responsable y fecha:

| Decisión                 | Recomendación inicial                                          | Estado    |
| ------------------------ | -------------------------------------------------------------- | --------- |
| Región Supabase          | la más cercana a República Dominicana con residencia aceptable | pendiente |
| Retención de auditoría   | 24 meses                                                       | pendiente |
| RPO base de datos        | 24 horas o menor                                               | pendiente |
| RTO                      | 4 horas o menor                                                | pendiente |
| Dueño de negocio         | persona con autoridad para aceptar el piloto                   | pendiente |
| Responsable técnico      | custodio de despliegue, alertas y restauración                 | pendiente |
| Responsable de seguridad | custodio de incidentes y rotación                              | pendiente |
| Costos recurrentes       | Supabase, hosting, dominio, correo, antivirus y monitoreo      | pendiente |

## Puerta de despliegue

Producción requiere proyectos y credenciales propiedad de la empresa, dominio,
SMTP, ClamAV privado, alertas activas y un respaldo verificado del entorno de
destino. Se aplican migraciones hacia adelante, se ejecutan pruebas sintéticas,
se comprueba telemetría y se entrega el runbook. No se usan credenciales
personales del desarrollador.

La aprobación final se guarda como evidencia externa con versión/commit,
resultados de pruebas, hallazgos resueltos, responsables, RPO/RTO, región,
costos y plan de reversión.
