import Foundation
import Testing
@testable import SoundIsleCore

struct DurationTextTests {
    @Test(arguments: [0.0, -1, -3_000, Double.nan, Double.infinity, -Double.infinity])
    func guardsNegativeAndNonFiniteDurations(_ seconds: Double) {
        #expect(DurationText.format(seconds) == "0:00")
    }

    @Test func formatsAudioDuration() {
        #expect(DurationText.format(32) == "0:32")
        #expect(DurationText.format(61.99) == "1:01")
        #expect(DurationText.format(3_601) == "60:01")
    }

    @Test func guardsOutOfRangeFiniteDuration() {
        // A malformed provider value must never trap while a list row renders.
        #expect(!DurationText.format(Double.greatestFiniteMagnitude).isEmpty)
    }
}

struct MusicModelContractTests {
    @Test func decodesMusicTrack() throws {
        let payload = Data(#"{"id":"003OUlho2HcRHC","title":"测试曲目","artist":"测试歌手 / 合作歌手","album":"测试专辑","duration":243,"artworkURL":"https://y.gtimg.cn/music/photo_new/T002R600x600M000004-test.jpg","requiresVIP":true,"demoResource":null,"palette":"mint"}"#.utf8)
        let track = try JSONDecoder().decode(Track.self, from: payload)
        #expect(track.id == "003OUlho2HcRHC")
        #expect(track.artist == "测试歌手 / 合作歌手")
        #expect(track.durationLabel == "4:03")
        #expect(track.requiresVIP)
        #expect(track.demoResource == nil)
        #expect(track.artworkURL?.host == "y.gtimg.cn")
    }

    @Test func decodesAbsentOptionalArtwork() throws {
        let payload = Data(#"{"id":"song","title":"无封面","artist":"歌手","album":"专辑","duration":0,"requiresVIP":false,"palette":"mint"}"#.utf8)
        let track = try JSONDecoder().decode(Track.self, from: payload)
        #expect(track.artworkURL == nil)
        #expect(track.duration == 0)
    }

    @Test func decodesPlaylistAndAccount() throws {
        let listData = Data(#"{"playlists":[{"id":"123456","title":"我的歌单","subtitle":"","artworkURL":null,"trackCount":120,"curator":"音乐漫游者","palette":"mint","isOwned":true}]}"#.utf8)
        let lists = try JSONDecoder().decode(PlaylistsResponse.self, from: listData)
        #expect(lists.playlists.count == 1)
        let playlist = try #require(lists.playlists.first)
        #expect(playlist.trackCount == 120)
        #expect(playlist.isOwned)
        let profileData = Data(#"{"id":"100001","nickname":"音乐漫游者","avatarURL":null,"membership":null}"#.utf8)
        let profile = try JSONDecoder().decode(UserProfile.self, from: profileData)
        #expect(profile.membership == nil)
    }

    @Test(arguments: [
        #"{"status":"sent","retryAfter":60}"#,
        #"{"status":"rateLimited","retryAfter":90}"#,
        #"{"status":"captcha","captchaURL":"https://y.qq.com/security/check"}"#
    ])
    func decodesSMSStates(_ json: String) throws {
        let challenge = try JSONDecoder().decode(SMSChallenge.self, from: Data(json.utf8))
        #expect(["sent", "rateLimited", "captcha"].contains(challenge.status))
        if challenge.status == "captcha" { #expect(challenge.captchaURL?.scheme == "https") }
        else { #expect((challenge.retryAfter ?? 0) > 0) }
    }

    @Test func decodesSearchAndLyrics() throws {
        let search = try JSONDecoder().decode(SearchResponse.self, from: Data(#"{"tracks":[],"hasMore":false}"#.utf8))
        #expect(search.tracks.isEmpty)
        #expect(!search.hasMore)
        let lyrics = try JSONDecoder().decode(LyricsResponse.self, from: Data(#"{"lines":[{"time":1.25,"text":"第一行","translation":"First line"},{"time":8,"text":"第二行","translation":null}]}"#.utf8))
        #expect(lyrics.lines.map(\.time) == [1.25, 8])
        #expect(lyrics.lines.first?.translation == "First line")
    }
}
