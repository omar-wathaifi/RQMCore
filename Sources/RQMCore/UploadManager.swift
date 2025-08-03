//
//  UploadFileManager.swift
//  RQMFramework
//
//  Created by User on 20/07/2025.
//

import Foundation
import NMSSH
import AVFoundation

public class UploadManager {
    public static let shared = UploadManager()
    
    let compressService = CompressService()
    
    private func getRemoteStorageCredentials() -> (address: String, port: String, directory: String, username: String, password: String)? {
        
        let settings = RQMCore.shared.cameraSettingService.getSavedCameraSettings()
        guard
//            let address = settings?.RemoteStorageAddress,
            let directory = settings?.RemoteStorageDirectory,
            let username = settings?.RemoteStorageUsername
//            let password = settings?.RemoteStoragePassword
        else {
            return nil
        }
//        let port = settings?.RemoteStoragePort ?? ""
//        return (address, port, directory, username, password)
        return ("192.168.0.36", "22", directory, username, "Glob@8899")
    }
    
    public func uploadFileBasedOnOption(localFileURL: URL, remoteFileName: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let settings = RQMCore.shared.cameraSettingService.getSavedCameraSettings()
        let ftpOption = settings?.RemoteStorageOption ?? "3"

        switch ftpOption {
        case "2":
            print("-----------> FTP Open <-----------")
            uploadFileToFTP(localFileURL: localFileURL,remoteFileName: remoteFileName, completion: completion)
       case "3":
           print("-----------> SFTP Open <-----------")
            uploadFileToSFTP(localFileURL: localFileURL,remoteFileName: remoteFileName, completion: completion)
        case "4":
            print("-----------> FTPS Open <-----------")
            uploadFileToFTPS(localFileURL: localFileURL,remoteFileName: remoteFileName, completion: completion)
        default:
            let error = NSError(domain: "UploadManager", code: 0, userInfo: [NSLocalizedDescriptionKey: "Invalid FTP option"])
            completion(.failure(error))
        }
    }
    

    /// Uploads a file to an FTP server
    func uploadFileToFTP(localFileURL: URL, remoteFileName: String, completion: @escaping (Result<Void, Error>) -> Void) {
        guard let creds = getRemoteStorageCredentials() else {
            completion(.failure(NSError(domain: "UploadManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing FTP credentials"])))
            return
        }

        // ✅ 1. Check if file exists and is not empty
        guard FileManager.default.fileExists(atPath: localFileURL.path) else {
            completion(.failure(NSError(domain: "UploadManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "File does not exist"])))
            return
        }

        guard let fileSize = try? FileManager.default.attributesOfItem(atPath: localFileURL.path)[.size] as? UInt64, fileSize > 0 else {
            completion(.failure(NSError(domain: "UploadManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "File is empty or unreadable"])))
            return
        }

        // ✅ 2. Get the date-based path
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy/MM/dd"
        let currentDatePath = dateFormatter.string(from: Date())  // e.g., 2025/07/24

        let fullRemotePath = "\(creds.directory)/\(currentDatePath)"
        let fullRemoteFilePath = "\(fullRemotePath)/\(remoteFileName)"
        
        print("Uploading file path -> \(fullRemoteFilePath)")

        // ✅ 3. Create nested folders via FTP
        createNestedFTPDirectory(
            host: creds.address,
            port: Int(creds.port) ?? 21,
            username: creds.username,
            password: creds.password,
            basePath: creds.directory,
            nestedPath: currentDatePath
        ) { result in
            switch result {
            case .success:
                print("✅ All folders created, proceeding to upload...")

                let ftpURLString = "ftp://\(creds.address):\(creds.port)\(fullRemoteFilePath)"
                guard let ftpURL = URL(string: ftpURLString) else {
                    completion(.failure(NSError(domain: "UploadManager", code: 4, userInfo: [NSLocalizedDescriptionKey: "Invalid FTP URL"])))
                    return
                }

                guard let inputStream = InputStream(url: localFileURL) else {
                    completion(.failure(NSError(domain: "UploadManager", code: 5, userInfo: [NSLocalizedDescriptionKey: "Unable to open local file stream"])))
                    return
                }

                var writeStream: Unmanaged<CFWriteStream>?
                writeStream = CFWriteStreamCreateWithFTPURL(nil, ftpURL as CFURL)

                guard let ftpStream = writeStream?.takeRetainedValue() else {
                    completion(.failure(NSError(domain: "UploadManager", code: 6, userInfo: [NSLocalizedDescriptionKey: "Unable to create FTP write stream"])))
                    return
                }

                CFWriteStreamSetProperty(ftpStream, CFStreamPropertyKey(rawValue: kCFStreamPropertyFTPUserName), creds.username as CFTypeRef)
                CFWriteStreamSetProperty(ftpStream, CFStreamPropertyKey(rawValue: kCFStreamPropertyFTPPassword), creds.password as CFTypeRef)

                inputStream.open()
                CFWriteStreamOpen(ftpStream)

                let bufferSize = 1024
                var buffer = [UInt8](repeating: 0, count: bufferSize)

                while inputStream.hasBytesAvailable {
                    let bytesRead = inputStream.read(&buffer, maxLength: bufferSize)
                    if bytesRead > 0 {
                        let bytesWritten = CFWriteStreamWrite(ftpStream, buffer, bytesRead)
                        if bytesWritten < 0 {
                            completion(.failure(NSError(domain: "UploadManager", code: 7, userInfo: [NSLocalizedDescriptionKey: "Failed to write to FTP"])))
                            inputStream.close()
                            CFWriteStreamClose(ftpStream)
                            return
                        }
                    } else {
                        break
                    }
                }

                inputStream.close()
                CFWriteStreamClose(ftpStream)

                print("✅ FTP upload completed: \(fullRemoteFilePath)")
                completion(.success(()))

            case .failure(let error):
                print("❌ Failed to create folders: \(error.localizedDescription)")
                completion(.failure(error))
            }
        }
    }

    /// Uploads a file to an SFTP server
    private func uploadFileToSFTP(localFileURL: URL, remoteFileName: String, completion: @escaping (Result<Void, Error>) -> Void) {
        guard let creds = getRemoteStorageCredentials() else {
            completion(.failure(NSError(domain: "UploadManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing SFTP credentials"])))
            return
        }
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy/MM/dd"
        let currentDate = dateFormatter.string(from: Date())

        let remoteDirectory = "\(creds.directory)/\(currentDate)"
        let remotePath = "\(remoteDirectory)/\(remoteFileName)"
        let host = creds.address
        let port = UInt(creds.port) ?? 22

        print("📤 SFTP Uploading file: \(remoteFileName)")
        print("SFTP Upload to \(host):\(port) -> \(remotePath)")

        DispatchQueue.global(qos: .background).async {
            let session = NMSSHSession(host: host, port: Int(port), andUsername: creds.username)
            session.connect()

            if session.isConnected {
                session.authenticate(byPassword: creds.password)

                if session.isAuthorized {
                    let sftp = NMSFTP(session: session)
                    sftp.connect()

                    if sftp.isConnected {
                        // Ensure remote directories exist
                        let components = remoteDirectory.split(separator: "/")
                        var currentPath = ""
                        for component in components {
                            currentPath += "/\(component)"
                            if !sftp.directoryExists(atPath: currentPath) {
                                let created = sftp.createDirectory(atPath: currentPath)
                                print("Created \(currentPath): \(created ? "✅" : "❌")")
                                if !created {
                                    DispatchQueue.main.async {
                                        completion(.failure(NSError(domain: "UploadManager", code: 7, userInfo: [NSLocalizedDescriptionKey: "Failed to create directory: \(currentPath)"])))
                                    }
                                    sftp.disconnect()
                                    session.disconnect()
                                    return
                                }
                            }
                        }

                        // Upload the file
                        let success = sftp.writeFile(atPath: localFileURL.path, toFileAtPath: remotePath)
                        sftp.disconnect()
                        session.disconnect()

                        DispatchQueue.main.async {
                            if success {
                                print("✅ File uploaded to \(remotePath)")
                                completion(.success(()))
                            } else {
                                completion(.failure(NSError(domain: "UploadManager", code: 4, userInfo: [NSLocalizedDescriptionKey: "SFTP write failed"])))
                            }
                        }
                        return
                    } else {
                        DispatchQueue.main.async {
                            completion(.failure(NSError(domain: "UploadManager", code: 6, userInfo: [NSLocalizedDescriptionKey: "SFTP connection failed"])))
                        }
                    }
                }
            }

            session.disconnect()
            DispatchQueue.main.async {
                completion(.failure(NSError(domain: "UploadManager", code: 5, userInfo: [NSLocalizedDescriptionKey: "SFTP connection or authentication failed"])))
            }
        }
    }

    /// Uploads a file to an FTPS server
    func uploadFileToFTPS(localFileURL: URL, remoteFileName: String, completion: @escaping (Result<Void, Error>) -> Void) {
        guard let creds = getRemoteStorageCredentials() else {
            completion(.failure(NSError(domain: "UploadManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing FTPS credentials"])))
            return
        }

        guard FileManager.default.fileExists(atPath: localFileURL.path) else {
            completion(.failure(NSError(domain: "UploadManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "File does not exist"])))
            return
        }

        guard let fileSize = try? FileManager.default.attributesOfItem(atPath: localFileURL.path)[.size] as? UInt64, fileSize > 0 else {
            completion(.failure(NSError(domain: "UploadManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "File is empty or unreadable"])))
            return
        }

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy/MM/dd"
        let currentDatePath = dateFormatter.string(from: Date())

        let fullRemotePath = "\(creds.directory)/\(currentDatePath)"
        let fullRemoteFilePath = "\(fullRemotePath)/\(remoteFileName)"
        
        print("Uploading file path -> \(fullRemoteFilePath)")

        createNestedFTPDirectory(
            host: creds.address,
            port: Int(creds.port) ?? 21,
            username: creds.username,
            password: creds.password,
            basePath: creds.directory,
            nestedPath: currentDatePath
        ) { result in
            switch result {
            case .success:
                print("✅ All folders created, proceeding to FTPS upload...")

                let ftpsURLString = "ftps://\(creds.address):\(creds.port)\(fullRemoteFilePath)"
                guard let ftpsURL = URL(string: ftpsURLString) else {
                    completion(.failure(NSError(domain: "UploadManager", code: 4, userInfo: [NSLocalizedDescriptionKey: "Invalid FTPS URL"])))
                    return
                }

                guard let inputStream = InputStream(url: localFileURL) else {
                    completion(.failure(NSError(domain: "UploadManager", code: 5, userInfo: [NSLocalizedDescriptionKey: "Unable to open local file stream"])))
                    return
                }

                var writeStream: Unmanaged<CFWriteStream>?
                writeStream = CFWriteStreamCreateWithFTPURL(nil, ftpsURL as CFURL)

                guard let ftpsStream = writeStream?.takeRetainedValue() else {
                    completion(.failure(NSError(domain: "UploadManager", code: 6, userInfo: [NSLocalizedDescriptionKey: "Unable to create FTPS write stream"])))
                    return
                }

                // Set FTP credentials
                CFWriteStreamSetProperty(ftpsStream, CFStreamPropertyKey(rawValue: kCFStreamPropertyFTPUserName), creds.username as CFTypeRef)
                CFWriteStreamSetProperty(ftpsStream, CFStreamPropertyKey(rawValue: kCFStreamPropertyFTPPassword), creds.password as CFTypeRef)

                // Enable SSL/TLS for FTPS
                CFWriteStreamSetProperty(ftpsStream, CFStreamPropertyKey(rawValue: kCFStreamPropertySocketSecurityLevel), kCFStreamSocketSecurityLevelTLSv1)
                
                let certPath = Bundle.main.path(forResource: "cert", ofType: "der")!
                let certData = try! Data(contentsOf: URL(fileURLWithPath: certPath)) as CFData
                guard let cert = SecCertificateCreateWithData(nil, certData) else {
                    completion(.failure(NSError(domain: "UploadManager", code: 98, userInfo: [NSLocalizedDescriptionKey: "Invalid certificate data — must be DER format"])))
                    return
                }

                // For production servers with self-signed certificates, uncomment these settings:
                let sslSettings: [String: Any] = [
                    kCFStreamSSLValidatesCertificateChain as String: true,
                    kCFStreamSSLCertificates as String: [cert],
                    kCFStreamSSLPeerName as String: kCFNull as Any
                ]
                CFWriteStreamSetProperty(ftpsStream, CFStreamPropertyKey(rawValue: kCFStreamPropertySSLSettings), sslSettings as CFTypeRef)

                inputStream.open()

                if !CFWriteStreamOpen(ftpsStream) {
                    completion(.failure(NSError(domain: "UploadManager", code: 8, userInfo: [NSLocalizedDescriptionKey: "Failed to open FTPS stream"])))
                    inputStream.close()
                    return
                }

                var streamStatus = CFWriteStreamGetStatus(ftpsStream)
                var retryCount = 0
                let maxRetries = 50 // Increased timeout for SSL handshake

                while streamStatus == CFStreamStatus.opening && retryCount < maxRetries {
                    Thread.sleep(forTimeInterval: 0.1)
                    streamStatus = CFWriteStreamGetStatus(ftpsStream)
                    retryCount += 1
                }
                
                if let err = CFWriteStreamCopyError(ftpsStream) {
                    print("❌ FTPS error: \(err)")
                } else {
                    print("✅ FTPS Success")
                }

                if streamStatus != CFStreamStatus.open {
                    let error = CFWriteStreamCopyError(ftpsStream)
                    let errorDescription = error != nil ? CFErrorCopyDescription(error!) as String : "Unknown SSL handshake error"
                    completion(.failure(NSError(domain: "UploadManager", code: 9, userInfo: [NSLocalizedDescriptionKey: "FTPS SSL handshake failed: \(errorDescription)"])))
                    inputStream.close()
                    CFWriteStreamClose(ftpsStream)
                    return
                }

                let bufferSize = 32768 // Increased buffer size for better performance
                var buffer = [UInt8](repeating: 0, count: bufferSize)

                while inputStream.hasBytesAvailable {
                    let bytesRead = inputStream.read(&buffer, maxLength: bufferSize)
                    if bytesRead > 0 {
                        let bytesWritten = CFWriteStreamWrite(ftpsStream, buffer, bytesRead)
                        if bytesWritten < 0 {
                            let error = CFWriteStreamCopyError(ftpsStream)
                            let errorDescription = error != nil ? CFErrorCopyDescription(error!) as String : "Unknown write error"
                            completion(.failure(NSError(domain: "UploadManager", code: 7, userInfo: [NSLocalizedDescriptionKey: "Failed to write to FTPS: \(errorDescription)"])))
                            inputStream.close()
                            CFWriteStreamClose(ftpsStream)
                            return
                        }
                    } else if bytesRead < 0 {
                        completion(.failure(NSError(domain: "UploadManager", code: 10, userInfo: [NSLocalizedDescriptionKey: "Error reading local file"])))
                        inputStream.close()
                        CFWriteStreamClose(ftpsStream)
                        return
                    } else {
                        break
                    }
                }

                inputStream.close()
                CFWriteStreamClose(ftpsStream)

                print("✅ FTPS upload completed: \(fullRemoteFilePath)")
                completion(.success(()))

            case .failure(let error):
                print("❌ Failed to create folders: \(error.localizedDescription)")
                completion(.failure(error))
            }
        }
    }
    
    func createNestedFTPDirectory(
        host: String,
        port: Int,
        username: String,
        password: String,
        basePath: String,
        nestedPath: String,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        var inputStream: InputStream?
        var outputStream: OutputStream?

        Stream.getStreamsToHost(withName: host, port: port, inputStream: &inputStream, outputStream: &outputStream)

        guard let input = inputStream, let output = outputStream else {
            completion(.failure(NSError(domain: "FTP", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to open streams."])))
            return
        }

        input.open()
        output.open()

        func readResponse() -> String {
            var buffer = [UInt8](repeating: 0, count: 1024)
            let len = input.read(&buffer, maxLength: buffer.count)
            return String(bytes: buffer.prefix(len), encoding: .utf8) ?? ""
        }

        func writeCommand(_ cmd: String) {
            guard let data = (cmd + "\r\n").data(using: .utf8) else { return }
            _ = data.withUnsafeBytes {
                output.write($0.bindMemory(to: UInt8.self).baseAddress!, maxLength: data.count)
            }
        }

        DispatchQueue.global().async {
            let welcome = readResponse()
            print("👋 Welcome: \(welcome)")

            // 2. USER
            writeCommand("USER \(username)")
            let userResp = readResponse()
            print("👤 USER response: \(userResp)")

            writeCommand("PASS \(password)")
            let passResp = readResponse()
            print("🔑 PASS response: \(passResp)")

            guard passResp.contains("230") else {
                input.close()
                output.close()
                print("❌ Login failed.")
                completion(.failure(NSError(domain: "FTP", code: 530, userInfo: [NSLocalizedDescriptionKey: "Login failed: \(passResp)"])))
                return
            }

            let components = nestedPath.split(separator: "/").map(String.init)
            var currentPath = basePath

            for folder in components {
                currentPath += "/\(folder)"
                writeCommand("MKD \(currentPath)")
                let response = readResponse()
                print("📥 MKD \(currentPath) → \(response)")

                if response.contains("550") && !response.lowercased().contains("exists") {
                    input.close()
                    output.close()
                    completion(.failure(NSError(domain: "FTP", code: 550, userInfo: [NSLocalizedDescriptionKey: "Error creating \(currentPath): \(response)"])))
                    return
                }
            }

            input.close()
            output.close()
            completion(.success(()))
        }
    }
    
    public func performSyncUploadFiles() -> Bool {
        NSLog("📊 [Sync] Starting files sync")
        
        let records = CoreDataManager.shared.fetchUnuploadedFilesRecords()
        NSLog("📊 [Sync] Fetched unuploaded \(records.count) record(s) from Core Data")

        if records.isEmpty {
            NSLog("ℹ️ [Sync] No data to sync")
            return true
        }

        let fileManager = FileManager.default
        guard let containerURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: "group.com.globitel.rqm.broadcast") else {
            NSLog("❌ [Sync] Failed to get App Group container URL")
            return false
        }
        let documentsURL = containerURL.appendingPathComponent("Library/Documents")

        var syncSuccess = true
        let dispatchGroup = DispatchGroup()

        func processNext(index: Int) {
            if index >= records.count {
                dispatchGroup.leave()
                return
            }
            let record = records[index]
            guard let fileName = record.value(forKey: "scDbFileName") as? String, !fileName.isEmpty else {
                NSLog("❌ [Sync] Record missing scDbFileName, skipping")
                processNext(index: index + 1)
                return
            }
            let fileURL = documentsURL.appendingPathComponent(fileName)
            NSLog("📤 [Sync] Compressing file: \(fileName)")
            compressService.compressVideo(url: fileURL) { compressedURL in
                guard let compressedURL = compressedURL else {
                    NSLog("❌ [Sync] Compression failed for \(fileName)")
                    syncSuccess = false
                    processNext(index: index + 1)
                    SendLogManager.shared.sendLog(messageId: "35")
                    return
                }
                NSLog("📤 [Sync] Uploading compressed file: \(fileName)")
                self.uploadFileBasedOnOption(localFileURL: compressedURL, remoteFileName: fileName) { result in
                    switch result {
                    case .success:
                        record.setValue(1, forKey: "isUploadedFile")
                        CoreDataManager.shared.saveContext()
                        NSLog("✅ [Sync] Uploaded file: \(fileName)")
                        SendLogManager.shared.sendLog(messageId: "26")
                        // Try to delete the compressed file
                        do {
                            try fileManager.removeItem(at: fileURL)
                            try fileManager.removeItem(at: compressedURL)
                            record.setValue(1, forKey: "isFileCleaned")
                            CoreDataManager.shared.saveContext()
                            NSLog("🗑️ [Sync] Deleted file: \(fileName)")
                        } catch {
                            NSLog("⚠️ [Sync] Failed to delete file \(fileName): \(error.localizedDescription)")
                            syncSuccess = false
                        }
                    case .failure(let error):
                        SendLogManager.shared.sendLog(messageId: "27")
                        let currentTries = record.value(forKey: "uploadedFileNumOfTries") as? Int ?? 0
                        record.setValue(currentTries + 1, forKey: "uploadedFileNumOfTries")
                        NSLog("❌ [Sync] FTP upload failed for \(fileName): \(error.localizedDescription)")
                        syncSuccess = false
                        CoreDataManager.shared.saveContext()
                    }
                    processNext(index: index + 1)
                }
            }
        }

        dispatchGroup.enter()
        processNext(index: 0)
        let result = dispatchGroup.wait(timeout: .now() + 60)
        if result == .timedOut {
            NSLog("⏰ [Sync] Network requests timed out")
            return false
        }
        NSLog("✅ [Sync] All records processed. Overall success: \(syncSuccess)")
        return syncSuccess
    }
}
