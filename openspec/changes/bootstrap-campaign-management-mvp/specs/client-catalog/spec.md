## Purpose

Define el catálogo jerárquico de organización, empresas cliente, marcas y plataformas que contextualiza todas las campañas.

## ADDED Requirements

### Requirement: Aislamiento organizacional
Cada empresa, marca y registro de plataforma SHALL pertenecer a una organización y SHALL respetar el aislamiento de acceso de esa organización.

#### Scenario: Creación de empresa
- **WHEN** un administrador crea una empresa cliente
- **THEN** el sistema la asocia a la organización activa y genera un código legible único dentro de ella

### Requirement: Relación entre empresa y marca
Cada marca SHALL pertenecer exactamente a una empresa cliente y solo usuarios autorizados para esa empresa SHALL poder consultarla o modificarla.

#### Scenario: Marca duplicada en una empresa
- **WHEN** se intenta crear una marca activa con el mismo nombre normalizado dentro de la misma empresa
- **THEN** el sistema rechaza el duplicado y señala el campo en conflicto

### Requirement: Archivo reversible
El sistema SHALL archivar empresas y marcas sin borrar su historial, y SHALL impedir nuevas campañas sobre elementos archivados.

#### Scenario: Empresa con campañas históricas
- **WHEN** un administrador archiva una empresa que posee campañas
- **THEN** la empresa deja de estar disponible para nuevas campañas y sus datos históricos permanecen consultables según permisos

### Requirement: Catálogo de plataformas
El sistema SHALL mantener un catálogo configurable de plataformas publicitarias y permitir asociar varias plataformas a una campaña.

#### Scenario: Plataforma deshabilitada
- **WHEN** una plataforma se deshabilita
- **THEN** no puede asignarse a campañas nuevas, pero las asociaciones históricas permanecen visibles
