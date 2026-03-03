//
//  EspeakWrapper.h
//  Objective-C wrapper for espeak-ng phonemization
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface EspeakWrapper : NSObject

/// Initialize espeak-ng with data path
/// @param dataPath Path to espeak-ng-data directory
/// @return YES if successful, NO otherwise
+ (BOOL)initializeWithDataPath:(NSString *)dataPath;

/// Convert text to IPA phonemes
/// @param text Input text (English)
/// @return IPA phoneme string with stress markers, or nil on error
+ (nullable NSString *)textToPhonemes:(NSString *)text;

/// Check if espeak is initialized
+ (BOOL)isInitialized;

/// Clean up espeak resources
+ (void)terminate;

@end

NS_ASSUME_NONNULL_END
