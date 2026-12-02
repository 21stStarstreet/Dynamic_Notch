// AirPodsModels.swift
// DynamicNotch / Features / AirPods
//
// Shared data models, animation phase state, battery readout, and spring
// curves used by AirPodsNotchAlertView, AirPods3DView, and BluetoothObserver.

import SwiftUI

// MARK: - AirPods Model Detection

enum AirPodsModel: Equatable {
    case airPodsPro2          // AirPods Pro (2nd generation) — oval bud shape
    case airPodsPro           // AirPods Pro (1st generation)
    case airPods4             // AirPods 4 — short stem
    case airPods3             // AirPods 3 — medium stem
    case airPods              // AirPods (1st/2nd gen) — long stem
    case airPodsMax           // AirPods Max — over-ear
    case unknown              // Generic Bluetooth — show compact non-animated card

    init(deviceName: String) {
        let lower = deviceName.lowercased()
        if lower.contains("airpods max") {
            self = .airPodsMax
        } else if lower.contains("airpods pro") {
            if lower.contains("2") || lower.contains("2nd") || lower.contains("2.") {
                self = .airPodsPro2
            } else {
                self = .airPodsPro
            }
        } else if lower.contains("airpods 4") || lower.contains("airpods4") {
            self = .airPods4
        } else if lower.contains("airpods 3") || lower.contains("airpods3") {
            self = .airPods3
        } else if lower.contains("airpods") {
            self = .airPods
        } else {
            self = .unknown
        }
    }

    var supportsFullAnimation: Bool {
        switch self {
        case .unknown: return false
        default: return true
        }
    }

    var displayName: String {
        switch self {
        case .airPodsPro2: return "AirPods Pro (2. Nesil)"
        case .airPodsPro:  return "AirPods Pro"
        case .airPods4:    return "AirPods 4"
        case .airPods3:    return "AirPods 3"
        case .airPods:     return "AirPods"
        case .airPodsMax:  return "AirPods Max"
        case .unknown:     return "Bluetooth Cihazı"
        }
    }

    var hasCase: Bool {
        switch self {
        case .airPodsMax: return false
        default: return true
        }
    }

    var budStyle: AirPodsBudStyle {
        switch self {
        case .airPodsPro2, .airPodsPro: return .oval
        case .airPods4, .airPods3:       return .shortStem
        case .airPods:                   return .longStem
        case .airPodsMax:                return .overEar
        case .unknown:                   return .oval
        }
    }
}

enum AirPodsBudStyle {
    case oval
    case shortStem
    case longStem
    case overEar
}

// MARK: - Animation Phase

enum AirPodsAnimationPhase: Equatable {
    case hidden
    case entering
    case revealingCase
    case openingLid
    case emergingBuds
    case showing
    case dismissing
}

// MARK: - Battery State

struct AirPodsBattery: Equatable {
    var left: Int?
    var right: Int?
    var caseLevel: Int?

    var hasAnyData: Bool { left != nil || right != nil || caseLevel != nil }

    static let unknown = AirPodsBattery(left: nil, right: nil, caseLevel: nil)
}

// MARK: - Animation Curves (Apple-calibrated springs)

enum AirPodsSpring {
    static let cardEnter  = Animation.spring(response: 0.52, dampingFraction: 0.80)
    static let caseReveal = Animation.spring(response: 0.40, dampingFraction: 0.72)
    static let lidOpen    = Animation.spring(response: 0.58, dampingFraction: 0.68)
    static let budsEmerge = Animation.spring(response: 0.48, dampingFraction: 0.65)
    static let settle     = Animation.spring(response: 0.36, dampingFraction: 0.82)
    static let dismiss    = Animation.spring(response: 0.44, dampingFraction: 0.90)
}
