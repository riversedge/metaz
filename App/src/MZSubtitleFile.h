#import <Foundation/Foundation.h>

@interface MZSubtitleTrack : NSObject
@property(nonatomic) uint32_t trackID;
@property(nonatomic, copy) NSString *language;
@property(nonatomic, copy) NSString *name;
@property(nonatomic, copy) NSString *format;
@property(nonatomic, copy) NSString *unsupportedReason;
@property(nonatomic, readonly) BOOL editable;
@property(nonatomic) BOOL forced;
@property(nonatomic) BOOL hasForcedSamples;
@property(nonatomic) uint32_t forcedCompanionTrackID;
@property(nonatomic) NSUInteger companionReferenceCount;
@property(nonatomic) int16_t alternateGroup;
@property(nonatomic) BOOL enabled;
@property(nonatomic, copy) NSString *extendedLanguage;
@property(nonatomic, retain) NSArray *flagOffsets;
@end

// Edits tx3g flags and subtitle pairing metadata. Media samples/offsets never move.
@interface MZSubtitleFile : NSObject
@property(nonatomic, readonly, retain) NSURL *url;
@property(nonatomic, readonly, retain) NSArray *tracks;
@property(nonatomic, readonly) NSUInteger editableTrackCount;
- (id)initWithURL:(NSURL *)url error:(NSError **)error;
- (MZSubtitleTrack *)trackWithID:(uint32_t)trackID;
- (BOOL)validatePairings:(NSError **)error;
// Explicit repair: match the companion's language/group and set regular/forced roles.
- (BOOL)matchCompanionSettingsForTrack:(MZSubtitleTrack *)track error:(NSError **)error;
- (MZSubtitleFile *)snapshotWithEdits:(NSError **)error;
- (BOOL)saveCopyToURL:(NSURL *)destination error:(NSError **)error;
@end
