## Purpose

Define el acceso interno por invitación y el aislamiento de información según membresía, rol y alcance operativo.

## ADDED Requirements

### Requirement: Acceso únicamente por invitación
El sistema SHALL impedir el registro público y permitir que un administrador invite usuarios a una organización con un rol inicial.

#### Scenario: Invitación válida
- **WHEN** un administrador invita un correo no registrado y asigna un rol permitido
- **THEN** el sistema crea una invitación de un solo uso, con vencimiento y registro de auditoría

#### Scenario: Intento de registro público
- **WHEN** una persona intenta crear una cuenta sin invitación vigente
- **THEN** el sistema rechaza la operación sin revelar si el correo ya existe

### Requirement: Autorización por membresía y alcance
El sistema SHALL autorizar cada operación según la organización activa, el rol, el alcance por empresa y la asignación al recurso.

#### Scenario: Acceso fuera de alcance
- **WHEN** un usuario solicita una campaña de una empresa fuera de su alcance
- **THEN** el sistema no devuelve el registro ni información que confirme su existencia

### Requirement: Separación de funciones
El sistema SHALL impedir que el solicitante apruebe su propia solicitud cuando el flujo requiera un aprobador independiente.

#### Scenario: Autoaprobación
- **WHEN** el creador de una solicitud intenta registrar su propia aprobación
- **THEN** el sistema rechaza la decisión y conserva la solicitud pendiente

### Requirement: MFA para cuentas privilegiadas
El sistema MUST exigir MFA a administradores, gerentes y aprobadores antes de permitir operaciones privilegiadas.

#### Scenario: Sesión privilegiada sin MFA
- **WHEN** un usuario con rol privilegiado inicia sesión sin completar el segundo factor
- **THEN** el sistema limita la sesión al proceso de enrolamiento o verificación de MFA

### Requirement: Gestión segura de sesiones
El sistema SHALL invalidar sesiones revocadas o pertenecientes a membresías suspendidas y no SHALL confiar solo en el estado mostrado por el cliente.

#### Scenario: Membresía suspendida
- **WHEN** se suspende la membresía de un usuario con una sesión activa
- **THEN** la siguiente operación protegida es rechazada y la sesión deja de conceder acceso de negocio
