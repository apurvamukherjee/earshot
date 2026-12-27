import os

enum Log {
    static let audio = Logger(subsystem: "com.apurvamukherjee.earshot", category: "audio")
    static let app = Logger(subsystem: "com.apurvamukherjee.earshot", category: "app")
}
