//
//  CameraSettingServices.swift
//  RQMFramework
//
//  Created by User on 16/07/2025.
//

import Foundation
import UIKit

public class CameraSettingServices {
    
    public static let shared = CameraSettingServices()
    
    public let baseURL = "https://globitelwfo.globitel.com:4466/connector/api/rqmclientconnector"
    private let userDefaults = UserDefaults.standard
    
    public func loadCameraSettings(deviceId: String, completion: @escaping (RQMFrameworkResult) -> Void) {
        guard !deviceId.isEmpty else {
            completion(.failure(.invalidData("Device ID not available")))
            return
        }
        
        let urlString = "\(baseURL)/loadcamerasettings?camerapcname=\(deviceId)"
        guard let url = URL(string: urlString) else {
            completion(.failure(.invalidData("Invalid URL")))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    completion(.failure(.networkError("Network error: \(error.localizedDescription)")))
                    return
                }
                
                guard let data = data else {
                    completion(.failure(.invalidData("No data received")))
                    return
                }
                
                // Check if response indicates device not found
                if let httpResponse = response as? HTTPURLResponse {
                    let settings = self?.getSavedCameraSettings()
                    if httpResponse.statusCode == 404 && settings == nil {
                        self?.showDeviceNotFoundDialog()
                        completion(.failure(.deviceNotFound))
                        return
                    }
                    let isEmptyResponse = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                       if isEmptyResponse?.isEmpty == true {
                           self?.showDeviceNotFoundDialog(title: "Device Not Registered", message: "This device is not yet registered on the server. Please contact your administrator or add the device through the management panel.")
                           self?.clearSavedSettings()
                           completion(.failure(.deviceNotFound))
                           return
                       }
                }
                
                do {
                    let settings = try JSONDecoder().decode(CameraSettings.self, from: data)
                    
                    // Save to UserDefaults
                    self?.saveCameraSettings(settings)
                    
                    completion(.success(settings))
                    
                } catch {
                    completion(.failure(.invalidData("Failed to parse response: \(error.localizedDescription)")))
                }
            }
        }
        
        task.resume()
    }
    
    private func saveCameraSettings(_ settings: CameraSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            userDefaults.set(data, forKey: "CameraSettings")
            print("[RQMCore]✅ Camera settings saved")
        }
    }
    
    public func getSavedCameraSettings() -> CameraSettings? {
        guard let data = userDefaults.data(forKey: "CameraSettings"),
              let settings = try? JSONDecoder().decode(CameraSettings.self, from: data) else {
            return nil
        }
        return settings
    }
    
    public func clearSavedSettings() {
        userDefaults.removeObject(forKey: "CameraSettings")
    }
    
    public func showDeviceNotFoundDialog(title: String? = nil, message: String? = nil) {
        DispatchQueue.main.async {
            if let topViewController = self.getTopViewController() {
                let alert = UIAlertController(
                    title: title ?? "Unable to Load Settings", // "Device Not Registered",
                    message: message ?? "There was a problem retrieving camera settings from the server. Please check your network connection or try again later.", // "This device is not yet registered on the server. Please contact your administrator or add the device through the management panel.",
                    preferredStyle: .alert
                )
                
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                topViewController.present(alert, animated: true)
            }
        }
    }
    
    private func getTopViewController() -> UIViewController? {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = windowScene.windows.first else {
            return nil
        }
        
        var topViewController = window.rootViewController
        
        while let presentedViewController = topViewController?.presentedViewController {
            topViewController = presentedViewController
        }
        
        if let navigationController = topViewController as? UINavigationController {
            topViewController = navigationController.visibleViewController
        }
        
        if let tabBarController = topViewController as? UITabBarController {
            topViewController = tabBarController.selectedViewController
        }
        
        return topViewController
    }
}
