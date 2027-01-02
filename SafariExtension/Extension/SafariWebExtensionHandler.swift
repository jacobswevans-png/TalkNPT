import SafariServices
import os

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: ["status": "ready", "assistant": "TalkNPT"]]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
}