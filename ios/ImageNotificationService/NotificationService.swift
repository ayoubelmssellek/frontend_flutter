import UserNotifications

final class NotificationService: UNNotificationServiceExtension {
    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var bestAttemptContent: UNMutableNotificationContent?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler

        guard let bestAttemptContent = request.content.mutableCopy() as? UNMutableNotificationContent else {
            contentHandler(request.content)
            return
        }

        self.bestAttemptContent = bestAttemptContent

        guard let imageUrl = imageUrl(from: bestAttemptContent.userInfo) else {
            contentHandler(bestAttemptContent)
            return
        }

        downloadAttachment(from: imageUrl) { attachment in
            if let attachment {
                bestAttemptContent.attachments = [attachment]
            }

            contentHandler(bestAttemptContent)
        }
    }

    override func serviceExtensionTimeWillExpire() {
        if let contentHandler, let bestAttemptContent {
            contentHandler(bestAttemptContent)
        }
    }

    private func imageUrl(from userInfo: [AnyHashable: Any]) -> URL? {
        let directImageUrl =
            userInfo["image_url"] as? String ??
            userInfo["image"] as? String

        if let directImageUrl, let url = URL(string: directImageUrl) {
            return url
        }

        if let fcmOptions = userInfo["fcm_options"] as? [String: Any],
           let image = fcmOptions["image"] as? String {
            return URL(string: image)
        }

        return nil
    }

    private func downloadAttachment(
        from url: URL,
        completion: @escaping (UNNotificationAttachment?) -> Void
    ) {
        URLSession.shared.downloadTask(with: url) { temporaryUrl, _, _ in
            guard let temporaryUrl else {
                completion(nil)
                return
            }

            let fileExtension = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
            let localUrl = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(fileExtension)

            do {
                if FileManager.default.fileExists(atPath: localUrl.path) {
                    try FileManager.default.removeItem(at: localUrl)
                }

                try FileManager.default.moveItem(at: temporaryUrl, to: localUrl)

                let attachment = try UNNotificationAttachment(
                    identifier: "image",
                    url: localUrl,
                    options: nil
                )

                completion(attachment)
            } catch {
                completion(nil)
            }
        }.resume()
    }
}
