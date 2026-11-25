import Foundation

enum DemoCatalog {
    static let tracks: [Track] = [
        Track(id: "demo-tide", title: "潮汐来信", artist: "声屿声音实验室", album: "向海而生", duration: 32, demoResource: "Tide", palette: "mint"),
        Track(id: "demo-orbit", title: "环城夜航", artist: "声屿声音实验室", album: "夜的另一面", duration: 32, demoResource: "Orbit", palette: "purple"),
        Track(id: "demo-dawn", title: "清晨，慢一点", artist: "声屿声音实验室", album: "一平米的阳光", duration: 32, demoResource: "Dawn", palette: "amber")
    ]
    static let playlists: [MusicPlaylist] = [
        MusicPlaylist(id: "demo-sea", title: "把日子交给海风", subtitle: "让思绪，随潮汐慢慢舒展", trackCount: 3, curator: "声屿精选 · 体验内容", palette: "mint"),
        MusicPlaylist(id: "demo-night", title: "城市进入静音模式", subtitle: "深夜的独处，也有自己的频率", trackCount: 3, curator: "声屿精选 · 体验内容", palette: "purple"),
        MusicPlaylist(id: "demo-sun", title: "一平米的阳光", subtitle: "为今天留一点温柔", trackCount: 3, curator: "声屿精选 · 体验内容", palette: "amber"),
        MusicPlaylist(id: "demo-focus", title: "专注，自有回响", subtitle: "轻盈的声音，安静地陪你", trackCount: 3, curator: "声屿精选 · 体验内容", palette: "blue")
    ]
    static var lyrics: [LyricLine] { [
        LyricLine(time: 0, text: "让声音，成为身边的风景"),
        LyricLine(time: 8, text: "此刻，只需要听见自己"),
        LyricLine(time: 16, text: "把思绪交给缓缓起伏的旋律"),
        LyricLine(time: 24, text: "这是声屿生成的器乐体验音频")
    ] }
}
