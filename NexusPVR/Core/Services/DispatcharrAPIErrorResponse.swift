//
//  DispatcharrAPIErrorResponse.swift
//  DispatcherPVR
//
//  The error shapes Dispatcharr answers with
//

import Foundation

nonisolated struct DispatcharrAPIErrorResponse: Decodable {
    let detail: String?
    let message: String?
    let error: String?
    let nonFieldErrors: [String]?
    let errors: [String: [String]]?

    enum CodingKeys: String, CodingKey {
        case detail, message, error, errors
        case nonFieldErrors = "non_field_errors"
    }

    var bestMessage: String? {
        [detail, message, error, nonFieldErrors?.first, errors?.values.first?.first].lazy.compactMap { $0?.nonEmpty }.first
    }
}
