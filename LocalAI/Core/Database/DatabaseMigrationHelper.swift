//
//  DatabaseMigrationHelper.swift
//  Database Migration Helper
//
//  Temporary helper to manually trigger migration

import Foundation

class DatabaseMigrationHelper {
    static func forceRunMigration() async {
        print("🔧 [Migration] Manually triggering database migration...")

        // This will be called from a temporary button in the UI
        // to force the migration to run

        // The migration logic is already in RAGDatabase.runMigrations()
        // This is just a trigger point
    }
}
