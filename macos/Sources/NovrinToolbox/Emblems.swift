import NovrinUI

extension Emblem {
    static let toolbox = Emblem(light: 0xCBB8FF, middle: 0x6236E0, dark: 0x210D6E, body: Emblem.square, marks: [
        .init("M72 104h96a12 12 0 0 1 12 12v46a12 12 0 0 1-12 12H72a12 12 0 0 1-12-12v-46a12 12 0 0 1 12-12ZM110 128v14h20v-14Z"),
        .init("M98 98V84a10 10 0 0 1 10-10h24a10 10 0 0 1 10 10v14", stroke: 10),
    ])
    static let calc = Emblem(light: 0xFFE3A8, middle: 0xD9731F, dark: 0x6A240A, body: Emblem.square, marks: [
        .init("M80 56h80a14 14 0 0 1 14 14v100a14 14 0 0 1-14 14H80a14 14 0 0 1-14-14V70a14 14 0 0 1 14-14ZM84 74v24h72V74ZM84 114v14h16v-14ZM112 114v14h16v-14ZM140 114v14h16v-14ZM84 144v14h16v-14ZM112 144v14h16v-14ZM140 144v14h16v-14Z", opacity: 0.94),
    ])
    static let clip = Emblem(light: 0xB8FFF0, middle: 0x1F9C93, dark: 0x0B4450, body: Emblem.folded, marks: [
        .init("M82 80h76a12 12 0 0 1 12 12v80a12 12 0 0 1-12 12H82a12 12 0 0 1-12-12V92a12 12 0 0 1 12-12ZM90 112v10h60v-10ZM90 134v10h60v-10ZM90 156v10h36v-10Z", opacity: 0.92),
        .init("M106 64h28a8 8 0 0 1 8 8v20H98V72a8 8 0 0 1 8-8Z"),
    ])
}
