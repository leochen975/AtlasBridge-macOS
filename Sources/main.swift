// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Darwin

let store = SystemCountryCacheStore()
let backupName = "countryCodeCache.original.plist"
let versionName = "os-build.original.txt"
func osBuild() throws -> Data {
    let p=Process(); let pipe=Pipe()
    p.executableURL=URL(fileURLWithPath:"/usr/bin/sw_vers"); p.arguments=["-buildVersion"]; p.standardOutput=pipe
    try p.run(); let data=pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    guard p.terminationStatus==0, !data.isEmpty else { throw AppError("Unable to read macOS build.") }
    return data
}
func ensureSafeSystemPath() throws {
    var f=stat(), d=stat()
    guard lstat(store.filePath,&f)==0, lstat(store.directoryPath,&d)==0,
          (f.st_mode & S_IFMT)==S_IFREG, (d.st_mode & S_IFMT)==S_IFDIR,
          f.st_uid==0, d.st_uid==0, !store.isLocked(),
          (d.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE))==0
    else { throw AppError("Unexpected file ownership/type or locked cache. No write.") }
}
func describe(_ d: Data) throws {
    guard let x = CountryCodePatcher.inspect(data:d) else { throw AppError("Unsupported country archive schema; no change.") }
    print("Combined:",x.combined,"WiFi:",x.wifi,"GeoIP:",x.geoIP,"Location:",x.location,"Referenced codes:",x.allCountryCodes)
}
func verify(_ data:Data, target:String) throws {
    guard let x=CountryCodePatcher.inspect(data:data),!x.allCountryCodes.isEmpty,x.allCountryCodes.allSatisfy({$0==target}) else {throw AppError("Country code verification failed.")}
}
do {
    let args=Array(CommandLine.arguments.dropFirst())
    switch args {
    case ["inspect"]:
        try describe(store.readBytes())
    case ["preview"]:
        let before=try store.readBytes()
        try describe(before)
        let p=try CountryCodePatcher.patch(data:before,to:"US")
        try verify(p.data,target:"US")
        print("Preview only, no write; changed country references:",p.replacedCount)
        try describe(p.data)
    case ["test"]:
        // Synthetic archive only. Never read or write the actual system cache in self-test.
        func uid(_ i:Int)->[String:Int] { ["CF$UID":i] }
        let objects:[Any] = [
            "$null",
            ["CombinedEstimate":uid(2),"LocalCountryEstimatesWiFiAPs":uid(2),"LocalCountryEstimatesGeoIP":uid(5),"LocalCountryEstimatesLocation":uid(2)],
            ["NS.objects":[uid(3)]],
            ["CountryCode":uid(4),"Timestamp":uid(8)],
            "CN",
            ["NS.objects":[uid(6)]],
            ["CountryCode":uid(7),"Timestamp":uid(8)],
            "US",
            ["NS.time":1234.0]
        ]
        let fixture:[String:Any]=["$archiver":"NSKeyedArchiver","$version":100000,"$top":["root":uid(1)],"$objects":objects]
        let data=try PropertyListSerialization.data(fromPropertyList:fixture,format:.binary,options:0)
        guard let initial=CountryCodePatcher.inspect(data:data),initial.combined==["CN"],initial.geoIP==["US"] else {throw AppError("Synthetic fixture inspection failed.")}
        let trial=try CountryCodePatcher.patch(data:data,to:"US")
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent("map-country-test-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? FileManager.default.removeItem(at:dir)}
        let temp=SystemCountryCacheStore(directoryPath:dir.path)
        try data.write(to:URL(fileURLWithPath:temp.filePath))
        try temp.writeBytes(trial.data)
        try verify(temp.readBytes(),target:"US")
        try temp.writeBytes(data)
        guard try temp.readBytes()==data else {throw AppError("Restore byte check failed.")}
        print("PASS: filesystem apply and exact byte restore on disposable copy, no lock.")
    case ["apply"]:
        guard geteuid()==0 else{throw AppError("Administrator authorization required.")}
        try ensureSafeSystemPath()
        let before=try store.readBytes()
        guard let info=CountryCodePatcher.inspect(data:before),info.combined.contains(where:{$0 != "US"}) else {throw AppError("Current combined country already US or unknown. No write.")}
        let patch=try CountryCodePatcher.patch(data:before,to:"US")
        try verify(patch.data,target:"US")
        let backups=try DiskBackups()
        guard try backups.loadRaw(backupName)==nil, try backups.loadRaw(versionName)==nil else{throw AppError("Original backup already exists; no repeated write.")}
        try backups.saveRaw(before,as:backupName)
        try backups.saveRaw(try osBuild(),as:versionName)
        guard try backups.loadRaw(backupName)==before else{throw AppError("Backup verification failed; no change.")}
        // Do not lock countryd. If a live daemon rewrites the file, we will report that rather than fighting it.
        do{
            guard try store.readBytes()==before else{throw AppError("Cache changed after backup; stopping without write.")}
            try store.writeBytes(patch.data)
            try verify(store.readBytes(),target:"US")
            print("APPLIED country cache only. No immutable lock. Exact original backup retained.")
            try describe(store.readBytes())
        }catch{
            guard let current=try? store.readBytes() else{throw AppError("Cache unavailable; backup retained; no speculative rollback.")}
            if current==before{throw error}
            guard current==patch.data else{throw AppError("Cache changed unexpectedly, possibly by macOS. Backup retained; no speculative rollback.")}
            do{
                try store.writeBytes(before)
                guard try store.readBytes()==before else{throw AppError("Rollback byte verification failed.")}
            }catch{throw AppError("Apply failed; original backup retained; automatic rollback not verified: "+error.localizedDescription)}
            throw AppError("Apply failed; exact original restored.")
        }
    case ["restore"]:
        guard geteuid()==0 else{throw AppError("Administrator authorization required.")}
        try ensureSafeSystemPath()
        let backups=try DiskBackups()
        guard let before=try backups.loadRaw(backupName) else{throw AppError("No backup. Nothing modified.")}
        guard let savedBuild=try backups.loadRaw(versionName),savedBuild == (try osBuild()) else {throw AppError("macOS build differs from backup, or metadata is missing. No automatic restore.")}
        _=try CountryCodePatcher.inspect(data:before).map{_ in true} ?? {throw AppError("Bad backup.")}()
        try store.writeBytes(before)
        guard try store.readBytes()==before else{throw AppError("Restore byte verification failed; backup retained.")}
        print("RESTORED exact backup bytes; original backup retained.")
        try describe(before)
    default: throw AppError("Usage: inspect | preview | test | apply | restore")
    }
}catch{
    fputs(error.localizedDescription+"\n",stderr);exit(1)
}
