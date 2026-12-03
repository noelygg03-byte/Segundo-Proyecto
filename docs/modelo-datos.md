# Modelo de datos

| Tabla/vista | Responsabilidad |
| --- | --- |
| `profiles` | Nombre visible enlazado a `auth.users`. |
| `festival_editions` | Datos y estado de archivo de cada edición. |
| `edition_members` | Relación única cuenta/edición y rol `owner`, `editor` o `reader`. |
| `edition_invitations` | Invitaciones con hash del token, correo, rol y caducidad de siete días. |
| `activities` | Agenda fechada y categorizada de la edición. |
| `expenses` | Importe total en céntimos, pagador, autor, fecha y categoría. |
| `expense_splits` | Importes asignados por persona, también en céntimos. |
| `edition_documents` | Metadatos del archivo privado guardado en Storage. |
| `edition_balances` | Vista calculada de pagado, asignado y saldo por miembro. |

Las llamadas transaccionales disponibles son `create_festival_edition`, `create_edition_invitation`, `accept_edition_invitation`, `save_edition_expense` y `delete_edition_expense`, además de las operaciones de archivo y gestión de miembros. La agenda admite escrituras sujetas a las políticas de propietario/editor y publica cambios por Realtime.

El bucket `festival-documents` es privado y limita el tamaño a 10 MB y los MIME a PDF, JPEG y PNG. Las rutas siguen `edition_id/user_id/document_id/nombre`. La lectura depende de pertenecer a la edición; las escrituras y eliminaciones dependen además del rol y autor.
