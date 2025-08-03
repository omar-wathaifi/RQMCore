//
//  CameraSettingsModel.swift
//  RQMFramework
//
//  Created by User on 13/07/2025.
//

import Foundation

public struct CameraSettings: Codable {
    public let CameraPC: String
    public let CameraUserName: String
    public let CameraId: String
    public let ShopID: String
    public let CameraNumber: String
    public let AudioSource: String
    public let VideoSource: String
    public let CaptureVideo: String
    public let CaptureAudio: String
    public let CaptureScreenCapture: String
    public let ContinuousCapture: String
    public let CapBuffSize: String
    public let CaptureSize: String
    public let CaptureLimitTimeout: String
    public let VideoQualityScale: String
    public let VideoFramerate: String
    public let VideoBitrate: String
    public let VideoWidth: String
    public let VideoHeight: String
    public let AudioFrequency: String
    public let AudioBitRate: String
    public let AudioLoudNorm: String
    public let AudioHighpass: String
    public let AudioLowpass: String
    public let AudioVolume: String
    public let ScQualityScale: String
    public let ScFramerate: String
    public let ScImageScale: String
    public let Status: String
    public let RemoteStorageOption: String
    public let RemoteStorageAddress: String
    public let RemoteStoragePort: String
    public let RemoteStorageDirectory: String
    public let RemoteStorageUsername: String
    public let RemoteStoragePassword: String
    public let RemoteStorageDomain: String
    public let UseSelfSignCer: String
    public let SftpAuthMethod: String
    public let WorkingTimeFrom: String
    public let WorkingTimeTo: String
    public let WorkingDays: String
    public let UploadTimeFrom: String
    public let UploadTimeTo: String
    public let UploadLimitPerDay: String
    public let StorageID: String
    public let EncryptFiles: String
    public let MergeVideoFiles: String
    public let AudioSpeed: String
    public let CaptureLocalTime: String
    public let ProcessToRun1: String
    public let ProcessArguments1: String
    public let ProcessToRun2: String
    public let ProcessArguments2: String
    public let StationType: String
    public let CopyTracesToFtp: String
    public let TracesFromDate: String
    public let TracesToDate: String
    public let ListeningPort: String
}

public struct CameraSettingsResponse: Codable {
    public let data: CameraSettings
}

public enum PermissionStatus {
    case granted
    case denied
    case notDetermined
    case restricted
}

public enum RQMFrameworkError: Error {
    case permissionDenied(String)
    case networkError(String)
    case deviceNotFound
    case invalidData(String)
    case unknown(String)
    case noInternetConnection
}

public enum RQMFrameworkResult {
    case success(CameraSettings)
    case failure(RQMFrameworkError)
    case permissionDenied(String)
}
