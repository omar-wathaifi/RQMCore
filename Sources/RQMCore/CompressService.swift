//
//  CompressService.swift
//  RQMFramework
//
//  Created by User on 22/07/2025.
//

import Foundation
import AVFoundation

class CompressService {
    
    public func compressVideo(url: URL, completion: @escaping (URL?) -> Void) {
        let asset = AVAsset(url: url)
        guard let exportSession = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetMediumQuality) else {
            completion(nil)
            return
        }
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let compressedVideoURL = documentsPath.appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: compressedVideoURL.path) {
            try? FileManager.default.removeItem(at: compressedVideoURL)
        }
        exportSession.outputURL = compressedVideoURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true
        exportSession.exportAsynchronously {
            if exportSession.status == .completed {
                completion(compressedVideoURL)
            } else {
                completion(nil)
            }
        }
    }
}
