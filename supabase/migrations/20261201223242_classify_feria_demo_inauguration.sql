update public.activities as activity
set category = 'official_event'
from public.festival_editions as edition
where activity.edition_id = edition.id
  and edition.title = 'Feria del Caballo 2027'
  and activity.title = 'Inauguracion de la Feria'
  and activity.category = 'other';