const editionBannerMaxWidth = 920.0;

double editionBannerHeight(double width) =>
    (width / 2.8).clamp(150.0, 210.0).toDouble();
