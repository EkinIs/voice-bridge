import Foundation
@main struct PresenceStateTests {
 static func main() {
  // A dead/stale service may not leave the PS5 light green.
  assert(PS5Presence.resolve(running:false,lastSeen:999,now:1000) == .inactive)
  assert(PS5Presence.resolve(running:true,lastSeen:nil,now:1000) == .pending)
  assert(PS5Presence.resolve(running:true,lastSeen:0,now:1000) == .never)
  assert(PS5Presence.resolve(running:true,lastSeen:990,now:1000) == .active)
  assert(PS5Presence.resolve(running:true,lastSeen:970,now:1000) == .active)
  assert(PS5Presence.resolve(running:true,lastSeen:969,now:1000) == .lastSeen(seconds:31))
  assert(PS5Presence.resolve(running:true,lastSeen:880,now:1000) == .lastSeen(seconds:120))
  assert(PS5Presence.resolve(running:true,lastSeen:1100,now:1000) == .pending)
  assert(PS5Presence.duration(45) == "Az önce")
  assert(PS5Presence.duration(120) == "2 dk önce")
  assert(PS5Presence.duration(7200) == "2 sa önce")
  assert(PS5Presence.duration(172800) == "2 gün önce")
  print("12 PS5 durum/zaman kontrolü geçti.")
 }
}
