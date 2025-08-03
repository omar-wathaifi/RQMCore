//
//  SendLogManager.swift
//  RQMFramework
//
//  Created by User on 20/07/2025.
//

import Foundation
import CoreData
import UIKit

enum MessageDetails: String {
    case messageId1 = "6"
    case messageId2 = "2"
    case messageId3 = "31"
//    case messageId4 = "31"
    case messageId5 = "38"
//    case messageId6 = "22"
    case messageId7 = "22"
    case messageId8 = "37"
    case messageId9 = "25"
//    case messageId10 = "6"
    case messageId11 = "23"
    case messageId12 = "24"
    case messageId13 = "26"
    case messageId14 = "21"
    case messageId15 = "34"
    case messageId16 = "35"
    case messageId17 = "36"
    case messageId18 = "27"
    case messageId100 = "100"

    var messageText: String {
        switch self {
        case .messageId1: return "Video/Audio start capture failure"
        case .messageId2: return "Start Rqm Client" // √
        case .messageId3: return "Client reject camera/Client reject audio"
//        case .messageId4: return "Client reject audio"
        case .messageId5: return "Shutdown RQMClient"
//        case .messageId6: return "Connection Available"
        case .messageId7: return "Lost Connection" // √
        case .messageId8: return "Failed to upload file" // √
        case .messageId9: return "Failed to insert new record" // √
//        case .messageId10: return "Screen capture permission has been denied"
        case .messageId11: return "Start Recording"
        case .messageId12: return "Stop Recording"
        case .messageId13: return "File uploaded success" // √
        case .messageId14: return "Insert new record success" // √
        case .messageId15: return "Failed to merge"
        case .messageId16: return "Failed to compress" // √
        case .messageId17: return "Failed to encrypt"
        case .messageId18: return "Upload failed, The current time is outside the allowed upload window." // √
        case .messageId100: return "Message: Rqm client active"
        }
    }
}

public class SendLogManager {

    public static let shared = SendLogManager()
    
    let modelName = "RQMModel"
    let entityName = "LogData"
    
    private(set) var persistentContainer: NSPersistentContainer!
    private(set) var context: NSManagedObjectContext!

    private init() {
        setupCoreDataStack()
    }

    private func setupCoreDataStack() {
        let attributes: [String: NSAttributeType] = [
            "shopId": .stringAttributeType,
            "cameraId": .stringAttributeType,
            "messageId": .stringAttributeType,
            "messageDetails": .stringAttributeType,
            "lastAgentId": .stringAttributeType,
            "userData1": .stringAttributeType,
            "isInsered": .integer16AttributeType,
        ]

        let entity = NSEntityDescription()
        entity.name = entityName
        entity.managedObjectClassName = NSManagedObject.self.description()

        var properties = [NSAttributeDescription]()

        for (name, type) in attributes {
            let attribute = NSAttributeDescription()
            attribute.name = name
            attribute.attributeType = type
            attribute.isOptional = true
            properties.append(attribute)
        }

        entity.properties = properties

        let model = NSManagedObjectModel()
        model.entities = [entity]

        let appGroupID = "group.com.globitel.rqm.broadcast"
        let fileManager = FileManager.default
        let storeURL: URL
        if let containerURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            let documentsURL = containerURL.appendingPathComponent("Library/Documents", isDirectory: true)
            try? fileManager.createDirectory(at: documentsURL, withIntermediateDirectories: true, attributes: nil)
            storeURL = documentsURL.appendingPathComponent("LogData.sqlite")
        } else {
            storeURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("LogData.sqlite")
        }

        let description = NSPersistentStoreDescription(url: storeURL)
        let container = NSPersistentContainer(name: modelName, managedObjectModel: model)
        container.persistentStoreDescriptions = [description]
        container.loadPersistentStores { (description, error) in
            if let error = error {
                fatalError("Core Data store failed \(error)")
            }
        }

        self.persistentContainer = container
        self.context = container.viewContext
    }
    
    private func saveContext() {
        if context.hasChanges {
            do {
                try context.save()
                print("New Logs saved successfully")
            } catch {
                print("Logs Data save failed: \(error)")
            }
        }
    }
    
    private func insertRecordData(from dict: [String: Any]) {
        let entity = NSEntityDescription.insertNewObject(forEntityName: entityName, into: context)

        for (key, value) in dict {
            entity.setValue(value, forKey: key)
        }

        saveContext()
    }
    
    public func fetchAllLogs() -> [NSManagedObject] {
        let request = NSFetchRequest<NSManagedObject>(entityName: entityName)
        do {
            return try context.fetch(request)
        } catch {
            print("Fetch failed: \(error)")
            return []
        }
    }
    
    public func fetchUninsertedLogs() -> [NSManagedObject] {
        let context = persistentContainer.viewContext
        let fetchRequest = NSFetchRequest<NSManagedObject>(entityName: entityName)

        fetchRequest.predicate = NSPredicate(format: "isInsered == %d", 0)

        do {
            let records = try context.fetch(fetchRequest)
            return records
        } catch {
            NSLog("❌ Failed to fetch uninserted records: \(error)")
            return []
        }
    }


    public func sendLog(messageId: String) {
        guard let message = MessageDetails(rawValue: messageId) else {
            print("Invalid message ID: \(messageId)")
            return
        }

        let settings = RQMCore.shared.cameraSettingService.getSavedCameraSettings()
        let cameraId = settings?.CameraId ?? ""
        let shopId = settings?.ShopID ?? ""
        let deviceId = settings?.CameraPC ?? ""
        let insertTime = ISO8601DateFormatter().string(from: Date())

        let urlStr = "\(CameraSettingServices.shared.baseURL)/SubmitLogMessagee"
        guard let url = URL(string: urlStr) else {
            print("Invalid URL")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "shopId": shopId,
            "cameraId": cameraId,
            "messageId": messageId,
            "messageDetails": message.messageText,
            "lastAgentId": deviceId,
            "userData1": insertTime
        ]

        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                print("SendLog failed: \(error)")
                let record: [String: Any] = [
                    "shopId": shopId,
                    "cameraId": cameraId,
                    "messageId": messageId,
                    "messageDetails": message.messageText,
                    "lastAgentId": deviceId,
                    "userData1": insertTime,
                    "isInsered": 0
                ]
                self.insertRecordData(from: record)
                return
            }

            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                print("SendLog failed: Bad response")
                let record: [String: Any] = [
                    "shopId": shopId,
                    "cameraId": cameraId,
                    "messageId": messageId,
                    "messageDetails": message.messageText,
                    "lastAgentId": deviceId,
                    "userData1": insertTime,
                    "isInsered": 0
                ]
                self.insertRecordData(from: record)
                return
            }

            print("Log sent successfully.")
        }.resume()
    }
    
    private func sendLogAgain(_ data: [String: String], completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: "\(CameraSettingServices.shared.baseURL)/SubmitLogMessage") else {
            NSLog("❌ [HTTP] Invalid URL")
            completion(false)
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 10.0 // 10 second timeout

        do {
            let jsonData = try JSONSerialization.data(withJSONObject: data, options: [])
            request.httpBody = jsonData
        } catch {
            NSLog("❌ [HTTP] JSON serialization failed: \(error)")
            completion(false)
            return
        }

        URLSession.shared.dataTask(with: request) { responseData, response, error in
            if let error = error {
                NSLog("❌ [HTTP] POST failed: \(error.localizedDescription)")
                completion(false)
                return
            }

            if let httpResponse = response as? HTTPURLResponse {
                NSLog("📦 [HTTP] POST status: \(httpResponse.statusCode)")
                
                let success = httpResponse.statusCode >= 200 && httpResponse.statusCode < 300
                
                if let data = responseData, let responseString = String(data: data, encoding: .utf8) {
                    NSLog("📦 [HTTP] Server Response: \(responseString)")
                }
                
                completion(success)
            } else {
                NSLog("⚠️ [HTTP] No HTTP response received")
                completion(false)
            }
        }.resume()
    }
    
    private func convertRecordToJSON(_ record: NSManagedObject) -> [String: String] {
        var result: [String: String] = [:]

        let keys = [
            "shopId", "cameraId", "messageId", "messageDetails", "lastAgentId", "userData1"
        ]

        for key in keys {
            if let value = record.value(forKey: key) {
                if let date = value as? Date {
                    let formatter = ISO8601DateFormatter()
                    result[key] = formatter.string(from: date)
                } else {
                    result[key] = "\(value)"
                }
            } else {
                result[key] = ""
            }
        }

        return result
    }
    
    public func performSync() -> Bool {
        NSLog("📊 [Sync] Starting data sync")
        
        let records = self.fetchUninsertedLogs()
        NSLog("📊 [Sync] Fetched \(records.count) log(s) from Core Data")

        if records.isEmpty {
            NSLog("ℹ️ [Sync] No data to sync")
            return true
        }

        var syncSuccess = true
        let dispatchGroup = DispatchGroup()
        
        for (index, record) in records.enumerated() {
            let json = self.convertRecordToJSON(record)
            NSLog("📤 [Sync] Sending log #\(index + 1): \(json)")
            dispatchGroup.enter()
            sendLogAgain(json) { success in
                if success {
                    // Set isRecInserted to 1
                    record.setValue(1, forKey: "isInsered")
                } else {
                    syncSuccess = false
                    NSLog("❌ [Sync] Failed to sync log #\(index + 1)")
                }
                self.saveContext()
                dispatchGroup.leave()
            }
        }
        
        let result = dispatchGroup.wait(timeout: .now() + 20) // 20 seconds timeout
        
        if result == .timedOut {
            NSLog("⏰ [Sync] Network requests timed out")
            return false
        }
        
        NSLog("✅ [Sync] All logs processed. Overall success: \(syncSuccess)")
        return syncSuccess
    }
}
