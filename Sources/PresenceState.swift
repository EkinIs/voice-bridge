import Foundation

enum PS5Presence: Equatable {
 case inactive, pending, never, active
 case lastSeen(seconds:Int64)
 static func resolve(running:Bool,lastSeen:Int64?,now:Int64) -> PS5Presence {
  guard running else {return .inactive}
  guard let lastSeen else {return .pending}
  guard lastSeen>0 else {return .never}
  guard lastSeen<=now+5 else {return .pending}
  let age=max(0,now-lastSeen)
  return age<=30 ? .active : .lastSeen(seconds:age)
 }
 static func duration(_ seconds:Int64) -> String {
  if seconds<60 {return "Az önce"}
  if seconds<3600 {return "\(seconds/60) dk önce"}
  if seconds<86400 {return "\(seconds/3600) sa önce"}
  return "\(seconds/86400) gün önce"
 }
}
