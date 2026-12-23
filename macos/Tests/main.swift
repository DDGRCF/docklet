import Foundation

func decode(_ text: String, _ control: Bool = false) throws -> [Command] {
    var parser = Commands(control: control)
    return try text.utf8.compactMap { try parser.consume($0) }
}
func answer(_ description: String) throws -> String {
    String(decoding: try JSONEncoder().encode(description), as: UTF8.self) + "\n"
}
let sdp = "v=0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\n"
let initial = try answer(sdp)
let ice = "!candidate:mock\n"
let full = try decode(initial + "1A" + ice + "4D")
precondition(full == [.answer(sdp), .screen(0), .quality(0), .ice("candidate:mock"), .screen(3), .quality(3)])
let controlled = try answer(sdp + "m=application 9 UDP/DTLS/SCTP webrtc-datachannel\r\n")
let commands = try decode(controlled,true)
precondition(commands.count == 1)
for bad in [controlled, try answer(sdp+"m=audio 1\n"), initial+"5", initial+"!bad\n", initial+String(repeating:ice,count:33)] {
    precondition((try? decode(bad)) == nil)
}
precondition((try? decode(initial,true)) == nil)
precondition(Control("m -512 512") == .move(-512,512))
precondition(Control("p 文字") == .paste("文字"))
for bad in ["k 16 32", "s 0","l x","m 1024 1","m -9223372036854775808 0","p \0","t "+String(repeating:"x",count:257)] {
    precondition(Control(bad) == nil)
}
let hd = Quality(width:3840,height:2160,level:0)
precondition(hd.width == 1920 && hd.height == 1080 && hd.fps == 60)
let portrait = Quality(width:1440,height:2560,level:1)
precondition(portrait.width == 720 && portrait.height == 1280 && portrait.fps == 30)
print("Swift 投屏指令、数据通道和画质测试通过")
