#import "MZSubtitleFile.h"

static uint32_t MZRead32(NSData *data, NSUInteger offset) {
    uint32_t value; [data getBytes:&value range:NSMakeRange(offset, 4)];
    return CFSwapInt32BigToHost(value);
}
static uint64_t MZRead64(NSData *data, NSUInteger offset) {
    uint64_t value; [data getBytes:&value range:NSMakeRange(offset, 8)];
    return CFSwapInt64BigToHost(value);
}
static NSError *MZSubtitleError(NSString *message) {
    return [NSError errorWithDomain:@"MetaZ.Subtitles" code:1
        userInfo:@{NSLocalizedDescriptionKey: message}];
}

// All offsets are checked before reads, including extended and parent-relative boxes.
static NSArray *MZBoxes(NSData *data, NSRange parent) {
    NSMutableArray *boxes = [NSMutableArray array];
    NSUInteger end = NSMaxRange(parent), pos = parent.location;
    if(end > data.length) @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid MP4 bounds." userInfo:nil];
    while(pos < end) {
        if(end - pos < 8) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated MP4 box." userInfo:nil];
        uint64_t size = MZRead32(data, pos);
        NSUInteger header = 8;
        if(size == 1) {
            if(end-pos < 16) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated extended MP4 box." userInfo:nil];
            size = MZRead64(data, pos+8); header = 16;
        } else if(size == 0) size = end-pos;
        if(size < header || size > end-pos) @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid MP4 box size." userInfo:nil];
        NSString *type = [[[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(pos+4,4)] encoding:NSISOLatin1StringEncoding] autorelease];
        [boxes addObject:@{@"type":type, @"start":@(pos), @"payload":@(pos+header), @"end":@(pos+(NSUInteger)size)}];
        pos += (NSUInteger)size;
    }
    return boxes;
}
static NSRange MZPayload(NSDictionary *box) {
    NSUInteger start = [box[@"payload"] unsignedIntegerValue];
    return NSMakeRange(start, [box[@"end"] unsignedIntegerValue]-start);
}
static NSDictionary *MZChild(NSData *data, NSDictionary *parent, NSString *type) {
    for(NSDictionary *box in MZBoxes(data, MZPayload(parent)))
        if([box[@"type"] isEqual:type]) return box;
    return nil;
}

@implementation MZSubtitleTrack
@synthesize trackID, language, forced, hasForcedSamples, flagOffsets;
- (void)dealloc { [language release]; [flagOffsets release]; [super dealloc]; }
@end

@implementation MZSubtitleFile {
    NSURL *_url;
    NSArray *_tracks;
    NSData *_movie;
    unsigned long long _movieOffset;
    NSDictionary *_attributes;
}
@synthesize url = _url, tracks = _tracks;

- (id)initWithURL:(NSURL *)url error:(NSError **)error {
    self = [super init];
    if(!self) return nil;
    @try {
        _url = [url copy];
        _attributes = [[[NSFileManager defaultManager] attributesOfItemAtPath:url.path error:error] retain];
        if(!_attributes) { [self release]; return nil; }
        NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:url error:error];
        if(!handle) { [self release]; return nil; }
        @try {
            unsigned long long length = [handle seekToEndOfFile], pos = 0;
            while(pos < length) {
                if(length-pos < 8) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated MP4 header." userInfo:nil];
                [handle seekToFileOffset:pos];
                NSData *head = [handle readDataOfLength:(NSUInteger)MIN(16, length-pos)];
                if(head.length < 8) @throw [NSException exceptionWithName:@"MP4" reason:@"Cannot read MP4 header." userInfo:nil];
                uint64_t size = MZRead32(head,0), header = 8;
                if(size == 1) {
                    if(head.length < 16) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated MP4 header." userInfo:nil];
                    size = MZRead64(head,8); header=16;
                } else if(size == 0) size=length-pos;
                if(size < header || size > length-pos) @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid MP4 size." userInfo:nil];
                uint32_t type = MZRead32(head,4);
                if(type == 0x6D6F6F66) @throw [NSException exceptionWithName:@"MP4" reason:@"Fragmented MP4 files are not supported by the subtitle editor." userInfo:nil];
                if(type == 0x6D6F6F76) {
                    if(_movie || size > 64*1024*1024) @throw [NSException exceptionWithName:@"MP4" reason:@"Unsupported duplicate or oversized movie box." userInfo:nil];
                    [handle seekToFileOffset:pos]; _movie = [[handle readDataOfLength:(NSUInteger)size] retain]; _movieOffset=pos;
                    if(_movie.length != size) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated movie box." userInfo:nil];
                }
                pos += size;
            }
        } @finally { [handle closeFile]; }
        if(!_movie) @throw [NSException exceptionWithName:@"MP4" reason:@"No MP4 movie metadata found." userInfo:nil];
        NSDictionary *root = [MZBoxes(_movie, NSMakeRange(0,_movie.length)) firstObject];
        if(MZChild(_movie,root,@"mvex")) @throw [NSException exceptionWithName:@"MP4" reason:@"Fragmented MP4 files are not supported by the subtitle editor." userInfo:nil];
        NSMutableArray *tracks = [NSMutableArray array];
        for(NSDictionary *track in MZBoxes(_movie,MZPayload(root))) {
            if(![track[@"type"] isEqual:@"trak"]) continue;
            NSDictionary *mdia=MZChild(_movie,track,@"mdia");
            if(!mdia) continue;
            NSDictionary *minf=MZChild(_movie,mdia,@"minf");
            if(!minf) continue;
            NSDictionary *stbl=MZChild(_movie,minf,@"stbl");
            if(!stbl) continue;
            NSDictionary *stsd=MZChild(_movie,stbl,@"stsd");
            if(!stsd || MZPayload(stsd).length < 8) continue;
            NSRange entries=MZPayload(stsd); entries.location+=8; entries.length-=8;
            NSArray *descriptions=MZBoxes(_movie,entries);
            if(descriptions.count != MZRead32(_movie,MZPayload(stsd).location+4))
                @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid sample-description count." userInfo:nil];
            NSMutableArray *offsets=[NSMutableArray array]; BOOL all=YES, some=NO;
            for(NSDictionary *sample in descriptions) {
                if(![sample[@"type"] isEqual:@"tx3g"]) continue;
                NSRange payload=MZPayload(sample);
                if(payload.length < 30) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated timed-text description." userInfo:nil];
                NSUInteger offset=payload.location+8;
                uint32_t flags=MZRead32(_movie,offset);
                all &= (flags & 0x80000000) != 0; some |= (flags & 0x40000000) != 0;
                [offsets addObject:@(offset)];
            }
            if(!offsets.count) continue;
            NSDictionary *tkhd=MZChild(_movie,track,@"tkhd"), *mdhd=MZChild(_movie,mdia,@"mdhd");
            if(!tkhd || !mdhd) continue;
            NSRange tk=MZPayload(tkhd), md=MZPayload(mdhd);
            if(tk.length < 1 || md.length < 1) continue;
            unsigned char tv=0,mv=0;
            [_movie getBytes:&tv range:NSMakeRange(tk.location,1)]; [_movie getBytes:&mv range:NSMakeRange(md.location,1)];
            if(tv > 1 || mv > 1) continue;
            NSUInteger idOffset=tv==1 ? 20:12, langOffset=mv==1 ? 32:20;
            if(tk.length < idOffset+4 || md.length < langOffset+2) continue;
            uint16_t lang; [_movie getBytes:&lang range:NSMakeRange(md.location+langOffset,2)]; lang=CFSwapInt16BigToHost(lang);
            char letters[4]={((lang>>10)&31)+0x60,((lang>>5)&31)+0x60,(lang&31)+0x60,0};
            MZSubtitleTrack *item=[[[MZSubtitleTrack alloc] init] autorelease];
            item.trackID=MZRead32(_movie,tk.location+idOffset); item.language=[NSString stringWithUTF8String:letters];
            item.flagOffsets=offsets; item.forced=all; item.hasForcedSamples=some;
            [tracks addObject:item];
        }
        _tracks=[tracks copy];
    } @catch(NSException *exception) {
        if(error) *error=MZSubtitleError(exception.reason);
        [self release]; return nil;
    }
    return self;
}

- (BOOL)saveCopyToURL:(NSURL *)destination error:(NSError **)error {
    NSFileManager *manager=[NSFileManager defaultManager];
    if([manager fileExistsAtPath:destination.path]) {
        if(error) *error=MZSubtitleError(@"Choose a new output filename. Existing files and the original are never overwritten.");
        return NO;
    }
    NSURL *temp=[[destination URLByDeletingLastPathComponent] URLByAppendingPathComponent:
        [NSString stringWithFormat:@".metaz-subtitles-%@.tmp",[[NSUUID UUID] UUIDString]]];
    BOOL success=NO;
    @try {
        NSDictionary *now=[manager attributesOfItemAtPath:_url.path error:error];
        if(!now) return NO;
        if(![now[NSFileSize] isEqual:_attributes[NSFileSize]] || ![now[NSFileModificationDate] isEqual:_attributes[NSFileModificationDate]]) {
            if(error) *error=MZSubtitleError(@"The source file changed. Reload it before saving subtitles."); return NO;
        }
        if(![manager copyItemAtURL:_url toURL:temp error:error]) return NO;
        NSFileHandle *file=[NSFileHandle fileHandleForUpdatingURL:temp error:error];
        if(!file) return NO;
        @try {
            [file seekToFileOffset:_movieOffset];
            if(![[file readDataOfLength:_movie.length] isEqual:_movie]) {
                if(error) *error=MZSubtitleError(@"The source movie metadata changed. Reload it before saving."); return NO;
            }
            for(MZSubtitleTrack *track in _tracks) {
                BOOL originallyForced=YES;
                for(NSNumber *number in track.flagOffsets)
                    originallyForced &= (MZRead32(_movie,number.unsignedIntegerValue) & 0x80000000) != 0;
                // Preserve mixed sample descriptions when this track has not been changed.
                if(track.forced == originallyForced) continue;
                for(NSNumber *number in track.flagOffsets) {
                NSUInteger offset=number.unsignedIntegerValue;
                uint32_t flags=MZRead32(_movie,offset);
                // Apple QTFF: All=0x80000000 requires Some=0x40000000.
                flags=track.forced ? flags | 0xC0000000 : flags & ~0x80000000;
                flags=CFSwapInt32HostToBig(flags);
                [file seekToFileOffset:_movieOffset+offset];
                [file writeData:[NSData dataWithBytes:&flags length:4]];
                }
            }
            [file synchronizeFile];
        } @finally { [file closeFile]; }
        success=[manager moveItemAtURL:temp toURL:destination error:error];
    } @catch(NSException *exception) { if(error) *error=MZSubtitleError(exception.reason); }
      @finally { if(!success) [manager removeItemAtURL:temp error:NULL]; }
    return success;
}
- (void)dealloc { [_url release]; [_tracks release]; [_movie release]; [_attributes release]; [super dealloc]; }
@end
