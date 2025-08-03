//
//  ScreenRecordingService.swift
//  RQMFramework
//
//  Created by User on 22/07/2025.
//

import Foundation
import SwiftUI
import ReplayKit

class ScreenRecordingService {
    
    init() {
    }
    
    public func startRecording() {
        let cameraSettings = RQMCore.shared.cameraSettingService.getSavedCameraSettings()
        if cameraSettings != nil {
            /// Check the screen capture only for now
            if cameraSettings!.CaptureScreenCapture == "True" {
//                isRecording = true
//                recordingTime = 0
                BroadcastPicker.startBroadcast()
//                timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
//                    recordingTime += 1
            } else {
//                self.errorMessage = "Screen capture is not allowed"
                print("Screen capture is not allowed")
            }
        } else {
//            self.errorMessage = "No camera settings found"
            print("No camera settings found")
        }
    }
    
    public func stopRecording() {
//        isRecording = false
//        timer?.invalidate()
//        timer = nil

        // Show alert to user
//        errorMessage = "To stop screen recording, please use the Control Center or tap the red status bar."
    }
}

struct BroadcastPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        picker.preferredExtension = "com.globitel.RQMClientIOS.RQMBroadcast"
        picker.showsMicrophoneButton = true
        return picker
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
    static func startBroadcast() {
        
        let settings = RQMCore.shared.cameraSettingService.getSavedCameraSettings()
        
        /// This's to send the data for the broadcast
        let defaults = UserDefaults(suiteName: "group.com.globitel.rqm.broadcast")
        defaults?.set(settings?.CameraNumber, forKey: "CameraNumber")
        defaults?.set(settings?.CameraId, forKey: "CameraId")
        defaults?.set(settings?.ShopID, forKey: "ShopID")
        defaults?.set(settings?.RemoteStorageDirectory, forKey: "RemoteStorageDirectory")
        defaults?.set(settings?.CameraPC, forKey: "CameraPC")
        defaults?.set(settings?.ScQualityScale, forKey: "scQualityScale")
        defaults?.set(settings?.VideoFramerate, forKey: "videoFramerate")
        defaults?.set(settings?.VideoBitrate, forKey: "videoBitrate")
        defaults?.set(settings?.CaptureSize, forKey: "captureSize")
        defaults?.set(settings?.StorageID, forKey: "StorageID")
        defaults?.synchronize()
        
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let _ = windowScene.windows.first?.rootViewController else { return }
        let picker = RPSystemBroadcastPickerView(frame: .zero)
        picker.preferredExtension = "com.globitel.RQMClientIOS.RQMBroadcast"
//        picker.showsMicrophoneButton = true
        for view in picker.subviews {
            if let button = view as? UIButton {
                button.sendActions(for: .allEvents)
                break
            }
        }
    }
}
