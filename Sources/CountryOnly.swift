// SPDX-License-Identifier: GPL-3.0-only
// Derived from yushu-ing/MacOverseas v1.4.7 (5692c37), Helper/LocationCore.swift.
// Modified 2026-12-26: country-code component only; dedicated root-owned backup path.
// Country cache only; no location preferences, kernel, hosts, certificates, or networking.
import Foundation
import Darwin
struct AppError: Error, LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
final class DiskBackups {
    static let directory = "/private/var/db/atlasbridge-country"
    let dirFD: Int32
    let lockFD: Int32
    init() throws {
        let path = Self.directory
        if mkdir(path, 0o700) != 0 && errno != EEXIST { throw AppError("无法创建备份目录。") }
        let dir = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard dir >= 0 else { throw AppError("无法安全打开备份目录。") }
        var info = stat()
        guard fstat(dir,&info) == 0, info.st_uid == 0, info.st_mode & 0o7777 == 0o700 else {
            close(dir); throw AppError("备份目录必须归 root 所有，权限为 0700。")
        }
        let lock = openat(dir,"lock",O_RDWR | O_CREAT | O_NOFOLLOW,0o600)
        guard lock >= 0 else { close(dir); throw AppError("无法打开备份锁。") }
        guard fstat(lock,&info) == 0, info.st_uid == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_mode & 0o7777 == 0o600, flock(lock,LOCK_EX | LOCK_NB) == 0 else {
            close(lock); close(dir); throw AppError("另一项定位操作正在进行，或备份锁权限不正确。")
        }
        dirFD = dir; lockFD = lock
    }
    deinit { close(lockFD); close(dirFD) }
}
struct CountryCacheInspection: Equatable {
    let combined: [String]
    let wifi: [String]
    let geoIP: [String]
    let location: [String]
    let allCountryCodes: [String]
}

enum CountryCodePatcher {
    static func isValidCountryCode(_ code: String) -> Bool {
        code.count == 2 && code.unicodeScalars.allSatisfy { $0.value >= 65 && $0.value <= 90 }
    }

    static func extractUID(_ value: Any?) -> Int? {
        guard let value else { return nil }
        if let dict = value as? [String: Any], let n = dict["CF$UID"] as? Int { return n }
        if let dict = value as? NSDictionary, let n = dict["CF$UID"] as? Int { return n }
        let s = String(describing: value)
        guard let range = s.range(of: #"value\s*=\s*(\d+)"#, options: .regularExpression) else { return nil }
        let digits = s[range].filter { $0.isASCII && $0.isNumber }
        return Int(digits)
    }

    static func inspect(data: Data) -> CountryCacheInspection? {
        guard let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let root = obj as? [String: Any] else { return nil }
        if let objects = root["$objects"] as? [Any] {
            var targetIndices = Set<Int>()
            for item in objects {
                if let dict = item as? [String: Any], let idx = extractUID(dict["CountryCode"]),
                   idx > 0, idx < objects.count, let s = objects[idx] as? String, isValidCountryCode(s) {
                    targetIndices.insert(idx)
                }
            }
            let topRootIdx = (root["$top"] as? [String: Any]).flatMap { extractUID($0["root"]) }
            let topDict = (topRootIdx.flatMap { ($0 >= 0 && $0 < objects.count) ? objects[$0] as? [String: Any] : nil }) ?? [:]
            func readList(_ key: String) -> [String] {
                guard let arrIdx = extractUID(topDict[key]), arrIdx > 0, arrIdx < objects.count,
                      let arrDict = objects[arrIdx] as? [String: Any],
                      let nsObjs = arrDict["NS.objects"] as? [Any] else { return [] }
                return nsObjs.compactMap { elem -> String? in
                    guard let estIdx = extractUID(elem), estIdx > 0, estIdx < objects.count,
                          let est = objects[estIdx] as? [String: Any],
                          let ccIdx = extractUID(est["CountryCode"]), ccIdx > 0, ccIdx < objects.count,
                          let cc = objects[ccIdx] as? String, isValidCountryCode(cc) else { return nil }
                    return cc
                }
            }
            let allCodes = targetIndices.sorted().compactMap { objects[$0] as? String }
            return CountryCacheInspection(
                combined: readList("CombinedEstimate"),
                wifi: readList("LocalCountryEstimatesWiFiAPs"),
                geoIP: readList("LocalCountryEstimatesGeoIP"),
                location: readList("LocalCountryEstimatesLocation"),
                allCountryCodes: allCodes
            )
        }
        return nil
    }

    static func patch(data: Data, to rawTarget: String) throws -> (data: Data, replacedCount: Int) {
        let target = rawTarget.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard isValidCountryCode(target) else {
            throw AppError("国家码无效，必须为两位大写字母（例如 US、JP）。")
        }
        var format = PropertyListSerialization.PropertyListFormat.binary
        let obj: Any
        do {
            obj = try PropertyListSerialization.propertyList(
                from: data,
                options: [.mutableContainersAndLeaves],
                format: &format
            )
        } catch {
            throw AppError("无法解析系统国家码缓存文件：\(error.localizedDescription)")
        }

        guard let root = obj as? NSMutableDictionary else {
            throw AppError("系统国家码缓存格式不受支持。")
        }

        var replaced = 0
        if let objects = root["$objects"] as? NSMutableArray {
            var codeIndices = Set<Int>()
            var timestampIndices = Set<Int>()
            for i in 0..<objects.count {
                guard let dict = objects[i] as? NSDictionary else { continue }
                if let ccIdx = extractUID(dict["CountryCode"]),
                   ccIdx > 0, ccIdx < objects.count,
                   let s = objects[ccIdx] as? String, isValidCountryCode(s) {
                    codeIndices.insert(ccIdx)
                    if let tsIdx = extractUID(dict["Timestamp"]),
                       tsIdx > 0, tsIdx < objects.count {
                        timestampIndices.insert(tsIdx)
                    }
                }
            }
            for idx in codeIndices.sorted() {
                objects[idx] = target
                replaced += 1
            }
            // Refresh only NSDate timestamps referenced by RDEstimate entries so countryd treats estimates as fresh.
            let nowRef = Date().timeIntervalSinceReferenceDate
            for idx in timestampIndices.sorted() {
                if let tsDict = objects[idx] as? NSMutableDictionary, tsDict["NS.time"] != nil {
                    tsDict["NS.time"] = nowRef
                }
            }
        } else {
            func walk(_ node: Any) {
                if let dict = node as? NSMutableDictionary {
                    for case let key as String in dict.allKeys {
                        if key == "CountryCode", let s = dict[key] as? String, isValidCountryCode(s) {
                            dict[key] = target
                            replaced += 1
                        } else if let child = dict[key] {
                            walk(child)
                        }
                    }
                } else if let arr = node as? NSMutableArray {
                    for i in 0..<arr.count { walk(arr[i]) }
                }
            }
            walk(root)
        }

        guard replaced > 0 else {
            throw AppError("未在国家码缓存中找到可替换的国家代码字段。")
        }

        let output: Data
        do {
            output = try PropertyListSerialization.data(fromPropertyList: root, format: format, options: 0)
        } catch {
            throw AppError("无法序列化修改后的国家码缓存：\(error.localizedDescription)")
        }

        if let verify = inspect(data: output) {
            guard !verify.allCountryCodes.isEmpty, verify.allCountryCodes.allSatisfy({ $0 == target }) else {
                throw AppError("国家码缓存核验未通过，未写入系统。")
            }
        }
        return (output, replaced)
    }
}

protocol RawBackups {
    func loadRaw(_ name: String) throws -> Data?
    func saveRaw(_ data: Data, as name: String) throws
    func removeRaw(_ name: String) throws
}

extension DiskBackups: RawBackups {
    private static let maxRawBackupSize = 1_048_576 // 1 MiB

    func loadRaw(_ name: String) throws -> Data? {
        let fd = openat(dirFD, name, O_RDONLY | O_NOFOLLOW)
        if fd < 0 && errno == ENOENT { return nil }
        guard fd >= 0 else { throw AppError("无法安全读取国家码备份。") }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_mode & 0o7777 == 0o600, info.st_size >= 0, info.st_size <= Self.maxRawBackupSize else {
            throw AppError("国家码备份的权限或大小不正确。")
        }
        let size = Int(info.st_size)
        var bytes = [UInt8](repeating: 0, count: size)
        var offset = 0
        while offset < size {
            let n = bytes.withUnsafeMutableBytes { buf -> Int in
                Darwin.read(fd, buf.baseAddress!.advanced(by: offset), size - offset)
            }
            guard n > 0 else { throw AppError("读取国家码备份失败。") }
            offset += n
        }
        return Data(bytes)
    }

    func saveRaw(_ data: Data, as name: String) throws {
        guard data.count <= Self.maxRawBackupSize else { throw AppError("国家码备份文件过大。") }
        let temp = ".write-raw-" + UUID().uuidString
        let fd = openat(dirFD, temp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw AppError("无法创建国家码备份。") }
        defer { close(fd); unlinkat(dirFD, temp, 0) }
        var offset = 0
        while offset < data.count {
            let n = data.withUnsafeBytes { buf -> Int in
                Darwin.write(fd, buf.baseAddress!.advanced(by: offset), data.count - offset)
            }
            guard n > 0 else { throw AppError("写入国家码备份失败。") }
            offset += n
        }
        guard fsync(fd) == 0 else { throw AppError("无法落盘国家码备份。") }
        guard linkat(dirFD, temp, dirFD, name, 0) == 0 else {
            throw AppError("国家码原始备份已存在或无法保存。")
        }
        guard fsync(dirFD) == 0 else { throw AppError("无法确认国家码备份已保存。") }
    }

    func removeRaw(_ name: String) throws {
        guard unlinkat(dirFD, name, 0) == 0 || errno == ENOENT else {
            throw AppError("无法清理已完成的国家码备份。")
        }
        guard fsync(dirFD) == 0 else { throw AppError("无法确认国家码备份清理状态。") }
    }
}

protocol CountryCacheStore {
    func exists() -> Bool
    func isLocked() -> Bool
    func readBytes() throws -> Data
    func writeBytes(_ data: Data) throws
}

final class SystemCountryCacheStore: CountryCacheStore {
    static let defaultDirectoryPath = "/private/var/db/com.apple.countryd"
    static let defaultFileName = "countryCodeCache.plist"

    let directoryPath: String
    let fileName: String
    var filePath: String { (directoryPath as NSString).appendingPathComponent(fileName) }

    init(directoryPath: String = SystemCountryCacheStore.defaultDirectoryPath, fileName: String = SystemCountryCacheStore.defaultFileName) {
        self.directoryPath = directoryPath
        self.fileName = fileName
    }

    func exists() -> Bool {
        var st = stat()
        return lstat(filePath, &st) == 0 && (st.st_mode & S_IFMT) == S_IFREG
    }

    func isLocked() -> Bool {
        var st = stat()
        guard lstat(filePath, &st) == 0 else { return false }
        return (st.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE)) != 0
    }

    func readBytes() throws -> Data {
        let dirFD = open(directoryPath, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard dirFD >= 0 else {
            throw AppError("系统国家码目录不存在或无法安全打开。")
        }
        defer { close(dirFD) }
        let fd = openat(dirFD, fileName, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else {
            throw AppError("系统国家码缓存文件不存在或不是常规文件。")
        }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG else {
            throw AppError("系统国家码缓存文件不存在或不是常规文件。")
        }
        guard st.st_size > 0, st.st_size <= 1_048_576 else {
            throw AppError("系统国家码缓存文件大小异常。")
        }
        let size = Int(st.st_size)
        var bytes = [UInt8](repeating: 0, count: size)
        var offset = 0
        while offset < size {
            let n = bytes.withUnsafeMutableBytes { buf -> Int in
                Darwin.read(fd, buf.baseAddress!.advanced(by: offset), size - offset)
            }
            guard n > 0 else { throw AppError("读取系统国家码缓存失败。") }
            offset += n
        }
        return Data(bytes)
    }

    func writeBytes(_ data: Data) throws {
        var dirStat = stat()
        guard lstat(directoryPath, &dirStat) == 0, (dirStat.st_mode & S_IFMT) == S_IFDIR else {
            throw AppError("系统国家码目录不存在或类型异常。")
        }
        let dirFD = open(directoryPath, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard dirFD >= 0 else {
            throw AppError("无法打开系统国家码目录（errno=\(errno)）。")
        }
        defer { close(dirFD) }

        var srcFD: Int32 = -1
        var fileStat = stat()
        var fileExists = false
        var committed = false

        let opened = openat(dirFD, fileName, O_RDONLY | O_NOFOLLOW)
        if opened >= 0 {
            srcFD = opened
            guard fstat(srcFD, &fileStat) == 0, (fileStat.st_mode & S_IFMT) == S_IFREG else {
                close(srcFD)
                throw AppError("国家码缓存路径不是常规文件，已拒绝修改。")
            }
            fileExists = true
        } else if errno != ENOENT {
            throw AppError("无法安全打开国家码缓存文件（可能为符号链接或权限受限，errno=\(errno)）。")
        }
        defer {
            if srcFD >= 0 {
                close(srcFD)
            }
        }

        guard (fileStat.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE)) == 0,
              (dirStat.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE)) == 0 else {
            throw AppError("Country cache or directory is immutable; no changes made.")
        }

        let originalFileMode: mode_t = fileExists ? (fileStat.st_mode & 0o7777) : 0o444
        let tempName = ".atlasbridge-cc-" + UUID().uuidString
        let tempFD = openat(dirFD, tempName, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o644)
        guard tempFD >= 0 else {
            throw AppError("无法创建国家码临时文件（errno=\(errno)）。")
        }
        defer {
            close(tempFD)
            if !committed { _ = unlinkat(dirFD, tempName, 0) }
        }
        var offset = 0
        while offset < data.count {
            let n = data.withUnsafeBytes { buf -> Int in
                Darwin.write(tempFD, buf.baseAddress!.advanced(by: offset), data.count - offset)
            }
            guard n > 0 else { throw AppError("写入国家码临时文件失败（errno=\(errno)）。") }
            offset += n
        }
        if fileExists && srcFD >= 0 {
            guard fcopyfile(srcFD, tempFD, nil, copyfile_flags_t(COPYFILE_ACL | COPYFILE_XATTR)) == 0 else { throw AppError("Unable to preserve cache ACL or extended attributes.") }
            if geteuid() == 0 {
                guard fchown(tempFD, fileStat.st_uid, fileStat.st_gid) == 0 else { throw AppError("Unable to preserve cache ownership.") }
            }
        }
        guard fsync(tempFD) == 0 else { throw AppError("国家码缓存落盘失败。") }
        guard fchmod(tempFD, originalFileMode) == 0 else { throw AppError("无法恢复国家码文件权限。") }
        guard renameat(dirFD, tempName, dirFD, fileName) == 0 else {
            throw AppError("无法原子替换国家码缓存文件（errno=\(errno)）。")
        }
        committed = true
        _ = fsync(dirFD)

        let postFD = openat(dirFD, fileName, O_RDONLY | O_NOFOLLOW)
        guard postFD >= 0 else {
            throw AppError("无法核验写入后的国家码缓存文件（errno=\(errno)）。")
        }
        defer { close(postFD) }

        var afterStat = stat()
        guard fstat(postFD, &afterStat) == 0,
              (afterStat.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE)) == 0,
              !fileExists || (afterStat.st_uid == fileStat.st_uid && afterStat.st_gid == fileStat.st_gid && (afterStat.st_mode & 0o7777) == originalFileMode) else {
            throw AppError("Unable to verify that the replaced cache is unlocked.")
        }

    }
}
