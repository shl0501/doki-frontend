import Foundation
import UIKit

/// 캐릭터별 모닝콜 수신 화면 배경. 사용자가 앨범에서 고른 사진을 **이 기기에만** 둔다.
///
/// 서버에 올리지 않는다 — 개인 사진을 서버로 보낼 이유가 없고, 배경은 이 폰에서
/// 전화가 울릴 때만 쓰인다. 그래서 다른 기기에서는 기본 배경으로 보인다.
/// 계정이 바뀌면 다른 사람 사진이 보이지 않게 회원 id 별 폴더에 둔다.
enum MorningCallBackground {
    /// 긴 변 기준 최대 픽셀. 원본(수천 px)을 그대로 두면 수신 화면이 뜰 때 디코딩이 늦다.
    static let maxPixel: CGFloat = 1600

    private static func directory(member: Int) -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return base.appending(path: "morningCallBackgrounds/\(member)", directoryHint: .isDirectory)
    }

    static func fileURL(characterID: String, member: Int? = currentMember) -> URL? {
        guard let member, let id = Int(characterID), id > 0 else { return nil }
        return directory(member: member)?.appending(path: "\(id).jpg")
    }

    private static var currentMember: Int? { TokenStore.isGuest ? nil : TokenStore.member?.id }

    static func hasImage(characterID: String) -> Bool {
        guard let url = fileURL(characterID: characterID) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func image(characterID: String) -> UIImage? {
        guard let url = fileURL(characterID: characterID) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    /// 고른 사진을 줄여 JPEG 로 저장한다. 이미지가 아니면 false.
    @discardableResult
    static func save(_ data: Data, characterID: String) -> Bool {
        guard let url = fileURL(characterID: characterID),
              let source = UIImage(data: data),
              let jpeg = downscaled(source).jpegData(compressionQuality: 0.82) else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try jpeg.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            return false
        }
    }

    static func remove(characterID: String) {
        guard let url = fileURL(characterID: characterID) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func targetSize(for size: CGSize) -> CGSize {
        let longest = max(size.width, size.height)
        guard longest > maxPixel, longest > 0 else { return size }
        let scale = maxPixel / longest
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    private static func downscaled(_ image: UIImage) -> UIImage {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let target = targetSize(for: pixels)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
