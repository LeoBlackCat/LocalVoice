//
//  EspeakWrapper.m
//  Objective-C wrapper for espeak-ng phonemization
//
//  Uses Swift PunctuationPreserver for 100% accurate punctuation handling
//

#import "EspeakWrapper.h"
#import <TargetConditionals.h>

#if !TARGET_OS_SIMULATOR
#import <espeak-ng/speak_lib.h>
#import <espeak-ng/espeak_ng.h>
#endif

// Import Swift bridge
#if __has_include("LocalVoice-Swift.h")
#import "LocalVoice-Swift.h"
#elif __has_include("tts-Swift.h")
#import "tts-Swift.h"
#else
#error "Swift bridging header not found. Make sure PhonemizationBridge.swift is added to the target."
#endif

static BOOL isInitialized = NO;
static dispatch_queue_t espeakQueue;

@implementation EspeakWrapper

+ (void)initialize {
    if (self == [EspeakWrapper class]) {
        // Create serial queue for thread safety (espeak uses global state)
        espeakQueue = dispatch_queue_create("com.neutts.espeak", DISPATCH_QUEUE_SERIAL);
    }
}

+ (BOOL)initializeWithDataPath:(NSString *)dataPath {
#if TARGET_OS_SIMULATOR
    // Simulator stub - espeak-ng not available
    NSLog(@"⚠️ [EspeakWrapper] Running on Simulator - espeak-ng not available, using stub");
    isInitialized = YES;  // Mark as initialized so Phonemizer falls back gracefully
    return YES;
#else
    __block BOOL success = NO;

    dispatch_sync(espeakQueue, ^{
        if (isInitialized) {
            success = YES;
            return;
        }

        const char *dataPathCStr = [dataPath UTF8String];
        // NSLog(@"🔧 Initializing espeak-ng with data path: %@", dataPath);

        // Verify files exist
        // NSFileManager *fm = [NSFileManager defaultManager];
        // NSArray *files = [fm contentsOfDirectoryAtPath:dataPath error:nil];
        // NSLog(@"📁 Files in data path: %@", files);

        // Initialize espeak (legacy API for iOS stability)
        // NSLog(@"🔄 Calling espeak_Initialize...");
        int sampleRate = espeak_Initialize(AUDIO_OUTPUT_SYNCHRONOUS, 0, dataPathCStr, 0);
        // NSLog(@"✓ espeak_Initialize returned sample rate: %d", sampleRate);

        if (sampleRate < 0) {
            NSLog(@"❌ espeak_Initialize failed with code: %d", sampleRate);
            success = NO;
            return;
        }

        // Set voice to American English
        espeak_ERROR err = espeak_SetVoiceByName("en-us");
        // NSLog(@"🔧 Setting voice 'en-us': result = %d", err);

        if (err != EE_OK) {
            // NSLog(@"⚠️ en-us failed, trying 'en_US'...");
            err = espeak_SetVoiceByName("en_US");
            // NSLog(@"🔧 Setting voice 'en_US': result = %d", err);
        }

        // Check active voice
        // espeak_VOICE *currentVoice = espeak_GetCurrentVoice();
        // if (currentVoice) {
        //     NSLog(@"✅ Active voice: name='%s', languages='%s', identifier='%s'",
        //           currentVoice->name ? currentVoice->name : "NULL",
        //           currentVoice->languages ? currentVoice->languages : "NULL",
        //           currentVoice->identifier ? currentVoice->identifier : "NULL");
        // } else {
        //     NSLog(@"⚠️ No voice is currently active");
        // }

        isInitialized = YES;
        success = YES;

        // NSLog(@"✅ espeak-ng initialized successfully");
    });

    return success;
#endif
}

// Raw espeak phonemization (WITHOUT punctuation preservation)
// Called by Swift PunctuationPreserver for each text chunk
+ (nullable NSString *)rawTextToPhonemes:(NSString *)text {
#if TARGET_OS_SIMULATOR
    // Simulator stub - return nil so Phonemizer uses fallback
    return nil;
#else
    if (!isInitialized || text.length == 0) {
        return nil;
    }

    __block NSString *result = nil;

    dispatch_sync(espeakQueue, ^{
        const char *textCStr = [text UTF8String];
        const char *textPtr = textCStr;

        NSMutableString *allPhonemes = [NSMutableString string];

        // Loop to get all phonemes (espeak processes in chunks)
        while (textPtr && *textPtr != '\0') {
            const char *startPtr = textPtr;

            // Convert text to IPA phonemes (mode 2 = IPA with stress)
            const char *phonemes = espeak_TextToPhonemes(
                (const void **)&textPtr,
                espeakCHARS_AUTO,
                2  // Mode 2 = IPA phonemes with stress markers
            );

            if (phonemes != NULL && strlen(phonemes) > 0) {
                NSString *chunk = [NSString stringWithUTF8String:phonemes];

                // Clean unwanted characters from espeak output
                // Remove apostrophes (espeak adds them for contractions)
                chunk = [chunk stringByReplacingOccurrencesOfString:@"'" withString:@""];
                // Remove superscript palatalization markers
                chunk = [chunk stringByReplacingOccurrencesOfString:@"ʲ" withString:@""];
                chunk = [chunk stringByReplacingOccurrencesOfString:@"ʷ" withString:@""];
                chunk = [chunk stringByReplacingOccurrencesOfString:@"ʰ" withString:@""];

                if (allPhonemes.length > 0) {
                    [allPhonemes appendString:@" "];
                }
                [allPhonemes appendString:chunk];
            }

            // Safety: break if pointer didn't advance
            if (textPtr == startPtr) {
                break;
            }
        }

        if (allPhonemes.length > 0) {
            // Clean up extra spaces
            result = [allPhonemes stringByReplacingOccurrencesOfString:@"  " withString:@" "];
            result = [result stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        }
    });

    return result;
#endif
}

+ (nullable NSString *)textToPhonemes:(NSString *)text {
    // NSLog(@"🔧 [EspeakWrapper] textToPhonemes called with: \"%@\"", text);

    if (!isInitialized) {
        NSLog(@"❌ [EspeakWrapper] espeak NOT INITIALIZED");
        return nil;
    }

    // Use Swift PunctuationPreserver for correct algorithm
    NSString *result = [PhonemizationBridge phonemizeWithText:text
                                              espeakPhonemizer:^NSString * _Nullable(NSString *chunk) {
        return [EspeakWrapper rawTextToPhonemes:chunk];
    }];

    // if (result) {
    //     NSLog(@"✅ [EspeakWrapper] Final result: \"%@\"", result);
    // } else {
    //     NSLog(@"❌ [EspeakWrapper] Failed to generate phonemes");
    // }

    return result;
}

+ (BOOL)isInitialized {
    return isInitialized;
}

+ (void)terminate {
#if TARGET_OS_SIMULATOR
    isInitialized = NO;
    NSLog(@"✅ espeak terminated (simulator stub)");
#else
    dispatch_sync(espeakQueue, ^{
        if (isInitialized) {
            espeak_Terminate();
            isInitialized = NO;
            NSLog(@"✅ espeak terminated");
        }
    });
#endif
}

@end
