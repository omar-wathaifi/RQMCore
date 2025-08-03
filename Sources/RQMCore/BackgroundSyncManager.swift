//
//  BackgroundSyncManager.swift
//  RQMFramework
//
//  Created by User on 17/07/2025.
//

import Foundation
import BackgroundTasks
import UIKit
import CoreData

public class BackgroundSyncManager {
    public static let shared = BackgroundSyncManager()
    private let taskIdentifier = "com.globitel.RQMClientIOS.refresh"
    private var backgroundTaskCompletion: ((Bool) -> Void)?

    private init() {}

    public func scheduleBackgroundSync() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskIdentifier)
        
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60) // 15 * 60 -> 15 minutes

        do {
            try BGTaskScheduler.shared.submit(request)
            NSLog("✅ [Sync] Scheduled background task for 15 minutes later")
            
            checkPendingTasks()
        } catch {
            NSLog("❌ [Sync] Failed to schedule background task: \(error.localizedDescription)")
            
            if let bgError = error as? BGTaskScheduler.Error {
                switch bgError.code {
                case .unavailable:
                    NSLog("❌ [Sync] Background tasks unavailable")
                case .tooManyPendingTaskRequests:
                    NSLog("❌ [Sync] Too many pending tasks - canceling and retrying")
                    BGTaskScheduler.shared.cancelAllTaskRequests()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        self.scheduleBackgroundSync()
                    }
                case .notPermitted:
                    NSLog("❌ [Sync] Background tasks not permitted")
                default:
                    NSLog("❌ [Sync] Other BGTaskScheduler error: \(bgError.localizedDescription)")
                }
            }
        }
    }

    public func checkPendingTasks() {
        BGTaskScheduler.shared.getPendingTaskRequests { requests in
            NSLog("📋 [Sync] Pending tasks: \(requests.count)")
            for request in requests {
                NSLog("📋 [Sync] Task: \(request.identifier), earliest: \(request.earliestBeginDate?.description ?? "nil")")
            }
        }
    }

    public func registerBackgroundTask() {
        let success = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            NSLog("📦 [Sync] Background task triggered")
            
            guard let refreshTask = task as? BGAppRefreshTask else {
                NSLog("❌ [Sync] Task is not BGAppRefreshTask")
                task.setTaskCompleted(success: false)
                return
            }
            
            self.handleBackgroundRecordsSync(task: refreshTask)
            self.handleBackgroundLogsSync(task: refreshTask)
            self.handleBackgroundUploadFilesSync(task: refreshTask)
        }
        
        NSLog("📝 [Sync] Registration result: \(success)")
        
        if !success {
            NSLog("❌ [Sync] Failed to register background task")
        }
    }
    
    private func handleBackgroundLogsSync(task: BGAppRefreshTask) {
        NSLog("🔄 [Sync] Background Logs sync started")
        
        scheduleBackgroundSync()
        
        task.expirationHandler = {
            NSLog("⏰ [Sync] Background task expired")
            task.setTaskCompleted(success: false)
        }
        
        let semaphore = DispatchSemaphore(value: 0)
        var syncSuccess = false
        
        DispatchQueue.global(qos: .background).async {
            syncSuccess = SendLogManager.shared.performSync()
            semaphore.signal()
        }
        
        let timeout = DispatchTime.now() + 25
        if semaphore.wait(timeout: timeout) == .timedOut {
            NSLog("⏰ [Sync] Sync operation timed out")
            task.setTaskCompleted(success: false)
        } else {
            NSLog("✅ [Sync] Background sync completed with success: \(syncSuccess)")
            task.setTaskCompleted(success: syncSuccess)
        }
    }

    private func handleBackgroundRecordsSync(task: BGAppRefreshTask) {
        NSLog("🔄 [Sync] Background Records sync started")
        
        scheduleBackgroundSync()
        
        task.expirationHandler = {
            NSLog("⏰ [Sync] Background task expired")
            task.setTaskCompleted(success: false)
        }
        
        let semaphore = DispatchSemaphore(value: 0)
        var syncSuccess = false
        
        DispatchQueue.global(qos: .background).async {
            syncSuccess = self.performSync()
            semaphore.signal()
        }
        
        let timeout = DispatchTime.now() + 25
        if semaphore.wait(timeout: timeout) == .timedOut {
            NSLog("⏰ [Sync] Sync operation timed out")
            task.setTaskCompleted(success: false)
        } else {
            NSLog("✅ [Sync] Background sync completed with success: \(syncSuccess)")
            task.setTaskCompleted(success: syncSuccess)
        }
    }

        private func handleBackgroundUploadFilesSync(task: BGAppRefreshTask) {
        NSLog("🔄 [Sync] Background upload files sync started")
        
        scheduleBackgroundSync()
        
        task.expirationHandler = {
            NSLog("⏰ [Sync] Background task expired")
            task.setTaskCompleted(success: false)
        }
        
        let semaphore = DispatchSemaphore(value: 0)
        var syncSuccess = false
        
        DispatchQueue.global(qos: .background).async {
            syncSuccess = UploadManager.shared.performSyncUploadFiles()
            semaphore.signal()
        }
        
        let timeout = DispatchTime.now() + 25
        if semaphore.wait(timeout: timeout) == .timedOut {
            NSLog("⏰ [Sync] Sync operation timed out")
            task.setTaskCompleted(success: false)
        } else {
            NSLog("✅ [Sync] Background sync completed with success: \(syncSuccess)")
            task.setTaskCompleted(success: syncSuccess)
        }
    }

    private func performSync() -> Bool {
        NSLog("📊 [Sync] Starting data sync")
        
        let records = CoreDataManager.shared.fetchUninsertedRecords()
        NSLog("📊 [Sync] Fetched \(records.count) record(s) from Core Data")

        if records.isEmpty {
            NSLog("ℹ️ [Sync] No data to sync")
            return true
        }

        var syncSuccess = true
        let dispatchGroup = DispatchGroup()
        
        for (index, record) in records.enumerated() {
            let json = self.convertRecordToJSON(record)
            NSLog("📤 [Sync] Sending record #\(index + 1): \(json)")

            dispatchGroup.enter()
            postDataToServer(json) { success in
                if success {
                    record.setValue(1, forKey: "isRecInserted")
                    SendLogManager.shared.sendLog(messageId: "21")
                } else {
                    let currentTries = record.value(forKey: "recInsertedNumOfTries") as? Int ?? 0
                    record.setValue(currentTries + 1, forKey: "recInsertedNumOfTries")
                    syncSuccess = false
                    SendLogManager.shared.sendLog(messageId: "25")
                    NSLog("❌ [Sync] Failed to sync record #\(index + 1)")
                }
                CoreDataManager.shared.saveContext()
                dispatchGroup.leave()
            }
        }
        
        let result = dispatchGroup.wait(timeout: .now() + 20)
        
        if result == .timedOut {
            NSLog("⏰ [Sync] Network requests timed out")
            return false
        }
        
        NSLog("✅ [Sync] All records processed. Overall success: \(syncSuccess)")
        return syncSuccess
    }

    private func convertRecordToJSON(_ record: NSManagedObject) -> [String: String] {
        var result: [String: String] = [:]

        let keys = [
            "terminalNum", "cameraId", "shopId", "ticketNum", "recTime", "finishTime",
            "duration", "webcamDbFileName", "directoryPath", "scDbFileName", "queueMsisdn",
            "customerId", "customerName", "agentID", "agentName", "storageId", "pcName", "skillGroup"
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

    private func postDataToServer(_ data: [String: String], completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: "\(CameraSettingServices.shared.baseURL)/InsertNewRec") else {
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
    
    public func performManualSync() {
        NSLog("🔧 [Sync] Manual sync triggered")
        DispatchQueue.global(qos: .background).async {
            let success = self.performSync()
            NSLog("🔧 [Sync] Manual sync completed: \(success)")
        }
    }
    
    public func cancelAllBackgroundTasks() {
        BGTaskScheduler.shared.cancelAllTaskRequests()
        NSLog("🚫 [Sync] Canceled all background tasks")
    }
}
