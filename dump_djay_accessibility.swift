import Foundation
import AppKit
import ApplicationServices

func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var result: CFTypeRef?
    return AXUIElementCopyAttributeValue(el, name as CFString, &result) == .success ? result : nil
}
func str(_ el: AXUIElement, _ name: String) -> String {
    guard let v = attr(el,name) else { return "" }
    if CFGetTypeID(v) == AXUIElementGetTypeID() { return "<AXElement>" }
    return String(describing: v).replacingOccurrences(of:"\t",with:" ").replacingOccurrences(of:"\n",with:" ")
}
func safe(_ s:String) -> String { s.replacingOccurrences(of:"\t",with:" ").replacingOccurrences(of:"\n",with:" ") }
let args = CommandLine.arguments
let output = args.count > 1 ? NSString(string:args[1]).expandingTildeInPath : NSHomeDirectory()+"/djay-accessibility-elements.tsv"
let maxNodes = args.count > 2 ? (Int(args[2]) ?? 25000) : 25000
let url = URL(fileURLWithPath:output)
try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
FileManager.default.createFile(atPath:output,contents:Data())
let file = try FileHandle(forWritingTo:url)
defer { try? file.close() }
func write(_ line:String) { if let d=(line+"\n").data(using:.utf8) { try? file.write(contentsOf:d) } }
write("index\tdepth\trole\tsubrole\ttitle\tdescription\tvalue\tmin\tmax\tidentifier\tparent")
print("Writing Accessibility dump to: \(output)")
guard AXIsProcessTrusted() else { print("ERROR: Accessibility permission required for Terminal. System Settings > Privacy & Security > Accessibility."); exit(2) }
guard let app = NSWorkspace.shared.runningApplications.first(where: { ($0.bundleIdentifier ?? "").lowercased().contains("algoriddim") && ($0.localizedName ?? "").lowercased().contains("djay") }) else { print("ERROR: djay Pro is not running."); exit(3) }
let root = AXUIElementCreateApplication(app.processIdentifier)
AXUIElementSetMessagingTimeout(root,0.12)
var queue:[(AXUIElement,Int,Int)] = [(root,0,-1)]
var cursor=0
var deck2Matches=0
while cursor < queue.count && cursor < maxNodes {
    let (el,depth,parent)=queue[cursor]
    AXUIElementSetMessagingTimeout(el,0.12)
    let role=str(el,kAXRoleAttribute)
    let subrole=str(el,kAXSubroleAttribute)
    let title=str(el,kAXTitleAttribute)
    let desc=str(el,kAXDescriptionAttribute)
    let value=str(el,kAXValueAttribute)
    let min=str(el,kAXMinValueAttribute)
    let max=str(el,kAXMaxValueAttribute)
    let identifier=str(el,kAXIdentifierAttribute)
    write([String(cursor),String(depth),safe(role),safe(subrole),safe(title),safe(desc),safe(value),safe(min),safe(max),safe(identifier),String(parent)].joined(separator:"\t"))
    let combined=(title+" "+desc+" "+identifier).lowercased()
    if combined.contains("deck 2") || combined.contains("deck2") || combined.contains("tempo") || combined.contains("pitch") || combined.contains("jog") || combined.contains("position") {
        if combined.contains("deck 2") || combined.contains("deck2") { deck2Matches += 1 }
        print("#\(cursor) \(role) \(title) | \(desc) | value=\(value)")
    }
    if depth < 35, let children=attr(el,kAXChildrenAttribute) as? [AXUIElement] {
        for child in children { queue.append((child,depth+1,cursor)) }
    }
    cursor += 1
}
print("Finished: \(cursor) elements, \(deck2Matches) Deck 2 matches. File: \(output)")
if cursor >= maxNodes { print("Reached node limit; run again with a larger second argument if needed.") }
