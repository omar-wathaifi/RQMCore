//
//  CoreDataManager.swift
//  RQMClientIOS
//
//  Created by User on 13/07/2025.
//

import Foundation
import CoreData

public class CoreDataManager {
    
    public static let shared = CoreDataManager()

    let modelName = "RQMModel"
    let entityName = "RecordData"

    private(set) var persistentContainer: NSPersistentContainer!
    private(set) var context: NSManagedObjectContext!

    private init() {
        setupCoreDataStack()
    }

    private func setupCoreDataStack() {
        let attributes: [String: NSAttributeType] = [
            "callID": .stringAttributeType,
            "terminalNum": .stringAttributeType,
            "cameraId": .stringAttributeType,
            "shopId": .stringAttributeType,
            "ticketNum": .stringAttributeType,
            "recTime": .dateAttributeType,
            "finishTime": .dateAttributeType,
            "duration": .stringAttributeType,
            "webcamDbFileName": .stringAttributeType,
            "directoryPath": .stringAttributeType,
            "scDbFileName": .stringAttributeType,
            "queueMsisdn": .stringAttributeType,
            "customerId": .stringAttributeType,
            "customerName": .stringAttributeType,
            "agentID": .stringAttributeType,
            "agentName": .stringAttributeType,
            "storageId": .stringAttributeType,
            "pcName": .stringAttributeType,
            "skillGroup": .stringAttributeType,
            "isRecInserted": .integer16AttributeType,
            "recInsertedNumOfTries": .integer16AttributeType,
            "isUploadedFile": .integer16AttributeType,
            "uploadedFileNumOfTries": .integer16AttributeType,
            "isFileCleaned": .integer16AttributeType,
            "fileCleanedNumOfTries": .integer16AttributeType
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
            storeURL = documentsURL.appendingPathComponent("RecordData.sqlite")
        } else {
            storeURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("RecordData.sqlite")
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

    public func saveContext() {
        if context.hasChanges {
            do {
                try context.save()
                print("New Record saved successfully")
            } catch {
                print("Record Data save failed: \(error)")
            }
        }
    }

    public func insertRecordData(from dict: [String: Any]) {
        let entity = NSEntityDescription.insertNewObject(forEntityName: entityName, into: context)

        for (key, value) in dict {
            entity.setValue(value, forKey: key)
        }

        saveContext()
    }

    public func fetchAllRecords() -> [NSManagedObject] {
        let request = NSFetchRequest<NSManagedObject>(entityName: entityName)
        do {
            return try context.fetch(request)
        } catch {
            print("Fetch failed: \(error)")
            return []
        }
    }
    
    func fetchUninsertedRecords() -> [NSManagedObject] {
        let context = persistentContainer.viewContext
        let fetchRequest = NSFetchRequest<NSManagedObject>(entityName: entityName)

        fetchRequest.predicate = NSPredicate(format: "isRecInserted == %d", 0)

        fetchRequest.sortDescriptors = [
            NSSortDescriptor(key: "recInsertedNumOfTries", ascending: true)
        ]

        do {
            let records = try context.fetch(fetchRequest)
            return records
        } catch {
            NSLog("❌ Failed to fetch uninserted records: \(error)")
            return []
        }
    }
    
    func fetchUnuploadedFilesRecords() -> [NSManagedObject] {
        let context = persistentContainer.viewContext
        let fetchRequest = NSFetchRequest<NSManagedObject>(entityName: entityName)

        fetchRequest.predicate = NSPredicate(format: "isRecInserted == %d AND isUploadedFile == %d", 1, 0)

        fetchRequest.sortDescriptors = [
            NSSortDescriptor(key: "uploadedFileNumOfTries", ascending: true)
        ]

        do {
            let records = try context.fetch(fetchRequest)
            return records
        } catch {
            NSLog("❌ Failed to fetch uninserted records: \(error)")
            return []
        }
    }
    
    func fetchInseredAndUploadedFilesRecords() -> [NSManagedObject] {
        let context = persistentContainer.viewContext
        let fetchRequest = NSFetchRequest<NSManagedObject>(entityName: entityName)

        fetchRequest.predicate = NSPredicate(format: "isRecInserted == %d AND isUploadedFile == %d", 1, 1)

        do {
            let records = try context.fetch(fetchRequest)
            return records
        } catch {
            NSLog("❌ Failed to fetch uninserted records: \(error)")
            return []
        }
    }
}

