package com.shiguang.focus;

/** Dimensions in dp. The XML splits the available height between header, weekdays and weeks. */
final class HeatmapReferenceLayout {
    final float width, height, padX, padTop, padBottom, gapX, gapY;
    final float title, number, unit, weekday, day, cellHeight;
    final boolean compact;

    HeatmapReferenceLayout(int requestedWidth, int requestedHeight, int weeks) {
        width = requestedWidth > 0 ? requestedWidth : 220;
        height = requestedHeight > 0 ? requestedHeight : 164;
        float scale = Math.min(width / 220f, height / 164f);
        padX = Math.min(20, width * .05f);
        padTop = Math.min(16, height * .052f);
        padBottom = Math.min(18, height * .062f);
        gapX = Math.min(2.5f, width * .0075f);
        float row = (height - padTop - padBottom) * .71f / weeks;
        gapY = Math.min(2, row * .08f);
        cellHeight = row - 2 * gapY;
        compact = cellHeight < 14;
        title = Math.max(9, 12 * scale);
        number = Math.max(11, 16 * scale);
        unit = Math.max(6.5f, 8 * scale);
        weekday = Math.max(7, 9 * scale);
        day = Math.min(Math.max(7.5f, 9.5f * scale), cellHeight * .68f);
    }
}
