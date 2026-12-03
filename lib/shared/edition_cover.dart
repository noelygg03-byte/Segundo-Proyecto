/// Imagen de portada de una edición.
///
/// La Feria del Caballo tiene su foto; el resto usa la ilustración del
/// mercado vecinal (con fondo transparente, se pinta sobre un cielo).
const _horseFairPhoto = 'assets/images/feria_caballo_2027.jpg';
const _marketIllustration =
    'assets/images/Mercado vecinal con música y color.png';

String editionCoverAsset(Map<String, dynamic> edition) =>
    edition['title'] == 'Feria del Caballo 2027'
    ? _horseFairPhoto
    : _marketIllustration;

/// True si la portada es una foto a sangre; false si es una ilustración
/// recortada que necesita un fondo detrás.
bool editionCoverIsPhoto(Map<String, dynamic> edition) =>
    editionCoverAsset(edition) == _horseFairPhoto;

/// Etiqueta de la transición Hero de la portada (tarjeta → cabecera).
String editionHeroTag(Map<String, dynamic> edition) =>
    'edition-cover-${edition['id']}';
