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
@property(nonatomic, retain) NSArray *flagOffsets;
@end

// Edits only tx3g sample-description flags. Media samples and offsets never change.
@interface MZSubtitleFile : NSObject
@property(nonatomic, readonly, retain) NSURL *url;
@property(nonatomic, readonly, retain) NSArray *tracks;
@property(nonatomic, readonly) NSUInteger editableTrackCount;
- (id)initWithURL:(NSURL *)url error:(NSError **)error;
- (BOOL)saveCopyToURL:(NSURL *)destination error:(NSError **)error;
@end
