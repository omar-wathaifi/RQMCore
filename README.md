# RQMCore

A Swift framework for iOS that handles camera and microphone permissions, device identification, and camera settings management for RQM (Remote Quality Monitoring) applications.

## Workflow Summary

1. Application Initialization and Camera Settings
2. Recording Process
3. Background Synchronization (Record Data)
4. File Upload (FTP/SFTP/FTPS)
5. Log Management

## Features

- 📷 **Camera & Microphone Permissions**: Automatic permission requests with proper error handling.
- 📱 **Device Identification**: Retrieves unique device identifier for API calls.
- 🌐 **API Integration**: Fetches camera settings from a remote server.
- 💾 **Local Storage**: Saves camera settings to `UserDefaults` and recording metadata to `Core Data`.
- 📤 **File Upload**: Manages file uploads via `FTP`, `SFTP`, and `FTPS`.
- 📝 **Logging**: Sends application logs to a remote server.
- 🚨 **Error Handling**: Comprehensive error handling with user-friendly dialogs.
- 🔒 **Security**: Secure API communication with proper timeout handling.

## Requirements

- iOS 15.0+
- Xcode 12.0+
- Swift 5.0+
- [NMSSH](https://github.com/NMSSH/NMSSH)

## Installation

1. Add the `RQMFramework` folder to your Xcode project.
2. Ensure the framework target is linked to your main app target.
3. Add the required permissions to your app's `Info.plist`:

```xml
<key>NSCameraUsageDescription</key>
<string>This app needs access to camera to capture video and images for RQM functionality.</string>
<key>NSMicrophoneUsageDescription</key>
<string>This app needs access to microphone to capture audio for RQM functionality.</string>
<key>UIBackgroundModes</key>
  <array>
    <string>fetch</string>
    <string>processing</string>
  </array>
<key>BGTaskSchedulerPermittedIdentifiers</key>
  <array>
    <string>com.globitel.RQMClientIOS.refresh</string>
  </array>
```
4. Install the `NMSSH` dependency using CocoaPods:
```ruby
platform :ios, '15.0'
use_frameworks!

target 'YourAppTarget' do
  pod 'NMSSH'
end
```
## Usage

### Basic Initialization

```swift
import RQMFramework

// Initialize the framework
RQMCore.shared.initialize { result in
    switch result {
    case .success(let cameraSettings):
        print("✅ Framework initialized successfully!")
        print("📷 Camera ID: \(cameraSettings.CameraId)")
        print("🏪 Shop ID: \(cameraSettings.ShopID)")
        
    case .failure(let error):
        print("❌ Framework initialization failed: \(error)")
        
    case .permissionDenied(let permissionError):
        print("🚫 Permission denied: \(permissionError)")
    }
}
```

### Screen Recording with `SampleHandler`

The `SampleHandler` class is responsible for processing screen recording data from a Broadcast Upload Extension. It captures video and audio samples, saves them into `.mp4` files, and stores recording metadata in `Core Data`.

#### Setup Instructions

1.  **Add a Broadcast Upload Extension Target**: In Xcode, go to `File > New > Target` and select `Broadcast Upload Extension`.
2.  **Enable App Groups**:
    *   In your main app target, go to the `Signing & Capabilities` tab and add the `App Groups` capability.
    *   Create a new App Group with an identifier like `group.com.globitel.rqm.broadcast`.
    *   Repeat the process for the Broadcast Upload Extension target, ensuring you use the exact same App Group identifier.
3.  **Link `RQMFramework`**: Ensure the `RQMFramework` is linked to your Broadcast Upload Extension target.

#### `SampleHandler.swift` Implementation

Here is an example implementation of the `SampleHandler.swift` file. This class captures screen recordings, splits them into segments, and saves metadata to `Core Data`.

```swift
import ReplayKit
import AVFoundation
import Photos
import RQMFramework

class SampleHandler: RPBroadcastSampleHandler {
    
    private let rqmCore = RQMCore.shared
    
    override init() {
        super.init()
        NSLog("[Broadcast] SampleHandler initialized using NSLog ✅")
    }
    
    var assetWriter: AVAssetWriter?
    var videoInput: AVAssetWriterInput?
    var audioInput: AVAssetWriterInput?
    var audioMicInput: AVAssetWriterInput?
    var isWriting = false
    var sessionStarted = false
    var groupName = "group.com.globitel.rqm.broadcast"
    var segmentStartTime: CMTime?
    var segmentIndex: Int = 0
    var currentSegmentFileName: String?
    var segmentDuration: CMTime = CMTime(seconds: 10, preferredTimescale: 600)
    var recTime: Date? // Track the start time for each segment/broadcast
    
    var outputURL: URL? {
        let fileManager = FileManager.default
        guard let containerURL = fileManager.containerURL(
                    forSecurityApplicationGroupIdentifier: groupName
        )?.appendingPathComponent("Library/Documents/") else {
            fatalError("no container directory")
        }
        do {
            try fileManager.createDirectory(
                at: containerURL,
                withIntermediateDirectories: true,
                attributes: nil
            )
        } catch {
            NSLog("[Broadcast] error creating \(containerURL) error \(error)")
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "dd_MM_yyyy_HHmmss"
        let timestamp = formatter.string(from: Date())
        let filename = "\(timestamp)_sc.mp4"
        let url = containerURL.appendingPathComponent(filename)
        NSLog("[Broadcast] Output URL is \(url)")
        return url
    }

    override func broadcastStarted(withSetupInfo setupInfo: [String : NSObject]?) {
        NSLog("[Broadcast] Started")
        segmentIndex = 0
        segmentStartTime = nil
        recTime = getLocalDate()
        let defaults = UserDefaults(suiteName: groupName)
        let captureSize = defaults?.string(forKey: "captureSize") ?? "5"
        let durationMinutes = Int(captureSize) ?? 5
        let durationSeconds = durationMinutes * 60
        NSLog("[Broadcast] duration in seconds is \(durationSeconds)")
        segmentDuration = CMTime(seconds: Double(durationSeconds), preferredTimescale: 600)
        
        // Remove previous file if exists
        if let url = outputURL, FileManager.default.fileExists(atPath: url.path) {
            NSLog("[Broadcast] Removing previous file at \(url.path)")
            try? FileManager.default.removeItem(at: url)
        }
        
        // Just initialize, don't start writing yet
        initializeNewSegment()
    }
    
    override func broadcastPaused() {
        NSLog("[Broadcast] broadcastPaused")
    }
    
    override func broadcastResumed() {
        NSLog("[Broadcast] broadcastResumed")
    }
    
    override func broadcastFinished() {
        NSLog("[Broadcast] Finished")
        finishCurrentSegment()
    }
    
    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard CMSampleBufferDataIsReady(sampleBuffer) else {
            NSLog("[Broadcast] Sample buffer not ready")
            return
        }
        
        let currentTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        
        // Initialize segment start time with first video frame
        if segmentStartTime == nil && sampleBufferType == .video {
            segmentStartTime = currentTime
            recTime = getLocalDate()
        }
        
        // Start session on first sample buffer (preferably video)
        if !sessionStarted && sampleBufferType == .video {
            guard let assetWriter = assetWriter else {
                NSLog("[Broadcast] ❌ AssetWriter is nil")
                return
            }
            
            // Start writing and session together
            guard assetWriter.startWriting() else {
                NSLog("[Broadcast] ❌ Failed to start writing: \(assetWriter.error?.localizedDescription ?? "Unknown error")")
                return
            }
            
            assetWriter.startSession(atSourceTime: currentTime)
            sessionStarted = true
            isWriting = true
            NSLog("[Broadcast] ✅ Session started at \(currentTime.value)/\(currentTime.timescale)")
        }
        
        guard isWriting && sessionStarted else {
            return
        }
        
        // Check if we need to start a new segment
        if let start = segmentStartTime,
           currentTime - start >= segmentDuration,
           sampleBufferType == .video {
            NSLog("[Broadcast] Segment duration reached, starting new segment")
            saveCurrentSegmentRecord()
            switchToNewSegment(at: currentTime)
            return
        }
        
        // Append sample buffers
        switch sampleBufferType {
        case .video:
            if let videoInput = videoInput, videoInput.isReadyForMoreMediaData {
                if !videoInput.append(sampleBuffer) {
                    NSLog("[Broadcast] ❌ Failed to append video buffer")
                }
            }
        case .audioApp:
            if let audioInput = audioInput, audioInput.isReadyForMoreMediaData {
                if !audioInput.append(sampleBuffer) {
                    NSLog("[Broadcast] ❌ Failed to append audioApp buffer")
                }
            }

        case .audioMic:
            if let audioMicInput = audioMicInput, audioMicInput.isReadyForMoreMediaData {
                if !audioMicInput.append(sampleBuffer) {
                    NSLog("[Broadcast] ❌ Failed to append audioMic buffer")
                }
            }
        @unknown default:
            NSLog("[Broadcast] Unknown sample buffer type")
        }
    }
    
    private func getLocalDate() -> Date {
        let timezone = TimeZone.current
        let seconds = TimeInterval(timezone.secondsFromGMT(for: Date()))
        return Date().addingTimeInterval(seconds)
    }
    
    private func initializeNewSegment() {
        do {
            let fileManager = FileManager.default
            guard let containerURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupName)?
                    .appendingPathComponent("Library/Documents/", isDirectory: true) else {
                NSLog("[Broadcast] ❌ Failed to get container URL for app group")
                return
            }
            
            try fileManager.createDirectory(at: containerURL, withIntermediateDirectories: true, attributes: nil)
            
            let formatter = DateFormatter()
            formatter.dateFormat = "dd_MM_yyyy_HHmmss"
            let timestamp = formatter.string(from: Date())
            let defaults = UserDefaults(suiteName: self.groupName)
            let cPc = defaults?.string(forKey: "CameraPC") ?? ""
            let fileName = "\(cPc)_\(timestamp)_sc.mp4"
            currentSegmentFileName = fileName
            let url = containerURL.appendingPathComponent(fileName)
            let videoQualityScale = defaults?.integer(forKey: "scQualityScale") ?? 15
            
            // Remove existing file if it exists
            if fileManager.fileExists(atPath: url.path) {
                try? fileManager.removeItem(at: url)
            }
            
            let (width, height): (Int, Int)
            switch videoQualityScale {
                case let scale where scale > 90:
                    (height, width) = (1080, 1920)
                case 60...89:
                    (height, width) = (720, 1280)
                default:
                    (height, width) = (480, 640)
            }
            
            NSLog("[Broadcast] Creating AVAssetWriter at \(url.path)")
            assetWriter = try AVAssetWriter(outputURL: url, fileType: .mp4)
            
            // Configure Video Input
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: 1 * 1000 * 1000,
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264High40,
                    AVVideoMaxKeyFrameIntervalKey: 30,
                    AVVideoExpectedSourceFrameRateKey: 30,
                    AVVideoAllowFrameReorderingKey: true,
                    AVVideoH264EntropyModeKey: AVVideoH264EntropyModeCABAC
                ]
            ]
            
            videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            videoInput?.expectsMediaDataInRealTime = true
            
            // Configure Audio Input
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 2,
                AVSampleRateKey: 48000,
                AVEncoderBitRateKey: 128000,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            
            audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audioMicInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            
            audioInput?.expectsMediaDataInRealTime = true
            audioMicInput?.expectsMediaDataInRealTime = true
            
            // Add inputs
            guard let videoInput = videoInput, assetWriter?.canAdd(videoInput) == true else {
                NSLog("[Broadcast] ❌ Cannot add video input")
                throw NSError(domain: "BroadcastError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Cannot add video input"])
            }
            assetWriter?.add(videoInput)
            NSLog("[Broadcast] Video input added")
            
            guard let audioInput = audioInput, assetWriter?.canAdd(audioInput) == true else {
                NSLog("[Broadcast] ❌ Cannot add audio input")
                throw NSError(domain: "BroadcastError", code: -2, userInfo: [NSLocalizedDescriptionKey: "Cannot add audio input"])
            }
//            assetWriter?.add(audioInput)
            if assetWriter?.canAdd(audioInput) == true {
                assetWriter?.add(audioInput)
                NSLog("[Broadcast] Audio input added")
            }
            if assetWriter?.canAdd(audioMicInput!) == true {
                assetWriter?.add(audioMicInput!)
                NSLog("[Broadcast] Audio Mic input added")
            }
            NSLog("[Broadcast] Audio input added")
            
            // Reset flags - DON'T start writing yet
            isWriting = false
            sessionStarted = false
            segmentStartTime = nil
            
        } catch {
            NSLog("[Broadcast] ❌ Error initializing AVAssetWriter: \(error)")
            finishBroadcastWithError(error)
        }
    }
    
    private func switchToNewSegment(at startTime: CMTime) {
        finishCurrentSegment { [weak self] in
            self?.segmentIndex += 1
            self?.initializeNewSegment()
            // Reset segment start time so it gets set with first video frame
            self?.segmentStartTime = nil
            self?.recTime = self?.getLocalDate()
        }
    }
    
    private func finishCurrentSegment(completion: (() -> Void)? = nil) {
        guard isWriting else {
            completion?()
            return
        }
        
        isWriting = false
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        
        NSLog("[Broadcast] Finishing current segment...")
        
        assetWriter?.finishWriting { [weak self] in
            guard let self = self else { return }
            
            if let error = self.assetWriter?.error {
                NSLog("[Broadcast] ❌ Writer error on segment finish: \(error.localizedDescription)")
            } else {
                NSLog("[Broadcast] ✅ Segment finished successfully")
            }
            
            // Save record and move file only when broadcast actually finishes
            if completion == nil {
                self.saveCurrentSegmentRecord()
                self.moveVideoToAppGroupContainer()
            }
            
            completion?()
        }
    }
    
    private func saveCurrentSegmentRecord() {
        let defaults = UserDefaults(suiteName: self.groupName)
        let cNum = defaults?.string(forKey: "CameraNumber") ?? ""
        let cId = defaults?.string(forKey: "CameraId") ?? ""
        let sId = defaults?.string(forKey: "ShopID") ?? ""
        let cPc = defaults?.string(forKey: "CameraPC") ?? ""
        let storageId = defaults?.string(forKey: "StorageID") ?? ""
        
        let finishTime = getLocalDate()
        let recTime = self.recTime ?? finishTime
        let duration = Int(round(finishTime.timeIntervalSince(recTime)))
        
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd"
        formatter.locale = Locale.current
        let directoryPath = formatter.string(from: Date())
        
        NSLog("[Broadcast] Saving record: \(cNum) \(cId) \(sId) \(cPc) \(currentSegmentFileName ?? "nil")")
        NSLog("[Broadcast] Times - Start: \(recTime), Finish: \(finishTime), Duration: \(duration)s")
        
        let record: [String: Any] = [
            "callID": "",
            "terminalNum": cNum,
            "cameraId": cId,
            "shopId": sId,
            "ticketNum": "",
            "recTime": recTime,
            "finishTime": finishTime,
            "duration": String(duration),
            "webcamDbFileName": "",
            "directoryPath": directoryPath,
            "scDbFileName": currentSegmentFileName ?? "",
            "queueMsisdn": "",
            "customerId": "Remote Booking Segment",
            "customerName": cPc,
            "agentID": cPc,
            "agentName": cPc,
            "storageId": storageId,
            "pcName": cPc,
            "skillGroup": "Support",
            "isRecInserted": 0,
            "recInsertedNumOfTries": 0,
            "isUploadedFile": 0,
            "uploadedFileNumOfTries": 0,
            "isFileCleaned": 0,
            "fileCleanedNumOfTries": 0
        ]
        
        rqmCore.coreDataManager.insertRecordData(from: record)
    }
    
    private func moveVideoToAppGroupContainer() {
        guard let sourceURL = self.outputURL else {
            NSLog("[Broadcast] ❌ outputURL is nil")
            return
        }

        let fileManager = FileManager.default

        guard let containerURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupName)?
                .appendingPathComponent("Library/Documents", isDirectory: true) else {
            NSLog("[Broadcast] ❌ Failed to get App Group container URL")
            return
        }

        do {
            try fileManager.createDirectory(at: containerURL, withIntermediateDirectories: true, attributes: nil)
            let destinationURL = containerURL.appendingPathComponent(sourceURL.lastPathComponent)

            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
                NSLog("[Broadcast] 🔁 Removed existing file at destination")
            }

            try fileManager.moveItem(at: sourceURL, to: destinationURL)
            NSLog("[Broadcast] ✅ Moved video to App Group container: \(destinationURL)")
        } catch {
            NSLog("[Broadcast] ❌ Error moving video file: \(error)")
        }
    }
}
```

### Accessing Saved Settings

```swift
// Get previously saved camera settings
if let savedSettings = RQMFramework.shared.getSavedCameraSettings() {
    print("Camera ID: \(savedSettings.CameraId)")
    print("Video Settings: \(savedSettings.VideoWidth)x\(savedSettings.VideoHeight)")
    print("Audio Settings: \(savedSettings.AudioFrequency)kHz")
}
```
### File Upload

The `UploadManager` class handles file uploads to a remote server based on the `RemoteStorageOption` retrieved from the camera settings. It supports `FTP`, `SFTP`, and `FTPS`.

```swift
import RQMFramework

// Example of uploading a file
let localFileURL = URL(fileURLWithPath: "/path/to/your/file.txt")
let remoteFileName = "file.txt"

UploadManager.shared.uploadFileBasedOnOption(localFileURL: localFileURL, remoteFileName: remoteFileName) { result in
    switch result {
    case .success:
        print("✅ File uploaded successfully!")
    case .failure(let error):
        print("❌ File upload failed: \(error)")
    }
}
```

### Logging
The `SendLogManager` class sends application logs to the remote server. Logs are stored in `Core Data` and sent when the application is active.
```swift
import RQMFramework
// Example of sending a log message
SendLogManager.shared.sendLog(messageId: "2") // "Start Rqm Client"
```

### Core Data
The framework uses Core Data to store recording metadata and application logs locally. The `CoreDataManager` and `SendLogManager` classes manage the Core Data stack.
The data models are created dynamically, so no `.xcdatamodeld` file is required.

### Clearing Saved Settings

```swift
RQMCore.shared.clearSavedSettings()
```

## API Response Structure

The framework expects the following JSON structure from the API:

```json
{
    "CameraPC": "2979783b32f6cefd",
    "CameraUserName": "",
    "CameraId": "1439",
    "ShopID": "30",
    "CameraNumber": "1",
    "AudioSource": "aq",
    "VideoSource": "aq",
    "CaptureVideo": "False",
    "CaptureAudio": "False",
    "CaptureScreenCapture": "True",
    "ContinuousCapture": "True",
    "CapBuffSize": "0",
    "CaptureSize": "100",
    "CaptureLimitTimeout": "0",
    "VideoQualityScale": "0",
    "VideoFramerate": "15",
    "VideoBitrate": "0",
    "VideoWidth": "320",
    "VideoHeight": "240",
    "AudioFrequency": "8",
    "AudioBitRate": "16",
    "AudioLoudNorm": "0",
    "AudioHighpass": "100",
    "AudioLowpass": "3500",
    "AudioVolume": "0",
    "ScQualityScale": "100",
    "ScFramerate": "14",
    "ScImageScale": "100",
    "Status": "1",
    "RemoteStorageOption": "3",
    "RemoteStorageAddress": "80.90.161.68",
    "RemoteStoragePort": "22",
    "RemoteStorageDirectory": "/APP",
    "RemoteStorageUsername": "S-Mahrok",
    "RemoteStoragePassword": "Glob@8899",
    "RemoteStorageDomain": "",
    "UseSelfSignCer": "False",
    "SftpAuthMethod": "3",
    "WorkingTimeFrom": "7/10/2025 9:00:00 AM",
    "WorkingTimeTo": "7/10/2025 11:55:00 PM",
    "WorkingDays": "",
    "UploadTimeFrom": "7/10/2025 12:00:00 AM",
    "UploadTimeTo": "7/10/2025 11:55:00 PM",
    "UploadLimitPerDay": "1000",
    "StorageID": "23",
    "EncryptFiles": "0",
    "MergeVideoFiles": "0",
    "AudioSpeed": "",
    "CaptureLocalTime": "0",
    "ProcessToRun1": "",
    "ProcessArguments1": "",
    "ProcessToRun2": "",
    "ProcessArguments2": "",
    "StationType": "2",
    "CopyTracesToFtp": "0",
    "TracesFromDate": "7/13/2025 9:58:43 AM",
    "TracesToDate": "7/13/2025 9:58:43 AM",
    "ListeningPort": "1350"
}
```

## Error Handling

The framework handles various error scenarios:

- **Permission Denied**: Shows appropriate error messages when camera/microphone access is denied
- **Device Not Found**: Displays a dialog when the API returns a 404 status
- **Network Errors**: Handles network connectivity issues
- **Invalid Data**: Manages JSON parsing errors
- **File Upload Errors**: Handles failures during `FTP`, `SFTP`, and `FTPS` uploads.

## Integration Example

### AppDelegate.swift

```swift
import UIKit
import RQMFramework

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        
        // Initialize RQM Framework
        RQMCore.shared.initialize { result in
            DispatchQueue.main.async {
//                isLoading = false
                print("Result => \(result)")
                
                switch result {
                case .success(let settings):
                    print("RQM Framework initialized with Camera ID: \(settings.CameraId)")
                case .failure(let error):
                    print("RQM Framework failed: \(error)")
                case .permissionDenied(let message):
                    print("RQM Framework permission denied: \(message)")
                }
            }
        }
        
        return true
    }
}
```

## API Endpoint

The framework makes a GET request to:
```
https://globitelwfo.globitel.com:4466/connector/api/rqmclientconnector/loadcamerasettings?camerapcname={deviceId}
```
The framework makes a POST request to:
```
https://globitelwfo.globitel.com:4466/connector/api/rqmclientconnector/SubmitLogMessagee
```
Where `{deviceId}` is the unique device identifier retrieved from `UIDevice.current.identifierForVendor?.uuidString`.

## License

This framework is proprietary and confidential. All rights reserved.

## Support

For technical support or questions, please contact the development team. 
