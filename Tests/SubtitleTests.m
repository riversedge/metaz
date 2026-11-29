#import <Foundation/Foundation.h>
#import "MZSubtitleFile.h"
static void check(BOOL condition, NSString *message) { if(!condition) { NSLog(@"FAIL: %@",message); exit(1); } }
static NSData *word(uint32_t v) { v=CFSwapInt32HostToBig(v); return [NSData dataWithBytes:&v length:4]; }
static NSData *box(NSString *name, NSData *payload) {
    NSMutableData *d=[NSMutableData dataWithData:word((uint32_t)payload.length+8)];
    [d appendData:[name dataUsingEncoding:NSASCIIStringEncoding]]; [d appendData:payload]; return d;
}
static NSData *join(NSArray *parts) { NSMutableData *d=[NSMutableData data]; for(NSData *p in parts) [d appendData:p]; return d; }
static NSData *fixture(uint32_t flags, BOOL extended, BOOL version1) {
    NSMutableData *tk=[NSMutableData dataWithLength:version1 ? 24:16]; uint8_t version=version1?1:0;
    [tk replaceBytesInRange:NSMakeRange(0,1) withBytes:&version]; [tk replaceBytesInRange:NSMakeRange(version1?20:12,4) withBytes:word(7).bytes];
    NSMutableData *md=[NSMutableData dataWithLength:version1?34:22]; [md replaceBytesInRange:NSMakeRange(0,1) withBytes:&version];
    uint16_t lang=CFSwapInt16HostToBig((5<<10)|(14<<5)|7); [md replaceBytesInRange:NSMakeRange(version1?32:20,2) withBytes:&lang];
    NSMutableData *entry=[NSMutableData dataWithLength:30]; [entry replaceBytesInRange:NSMakeRange(8,4) withBytes:word(flags).bytes];
    NSData *stsd=box(@"stsd",join(@[word(0),word(1),box(@"tx3g",entry)]));
    NSData *trak=box(@"trak",join(@[box(@"tkhd",tk),box(@"mdia",join(@[box(@"mdhd",md),box(@"minf",box(@"stbl",stsd))]))]));
    NSData *moov=box(@"moov",trak);
    if(extended) { uint64_t size=CFSwapInt64HostToBig(trak.length+16); moov=join(@[word(1),[@"moov" dataUsingEncoding:NSASCIIStringEncoding],[NSData dataWithBytes:&size length:8],trak]); }
    return join(@[box(@"ftyp",[@"isom0000isom" dataUsingEncoding:NSASCIIStringEncoding]),moov,box(@"mdat",[@"unchanged video audio captions chapters artwork" dataUsingEncoding:NSUTF8StringEncoding])]);
}
int main(int argc,const char **argv) { @autoreleasepool {
    NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    NSURL *source=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"source.mp4"]];
    for(NSNumber *ext in @[@NO,@YES]) for(NSNumber *ver in @[@NO,@YES]) for(NSNumber *flag in @[@0,@0x20000000,@0x40000000,@0xC0000000]) {
        NSData *original=fixture(flag.unsignedIntValue,ext.boolValue,ver.boolValue); [original writeToURL:source atomically:YES]; NSError *error=nil;
        MZSubtitleFile *file=[[[MZSubtitleFile alloc] initWithURL:source error:&error] autorelease];
        check(file!=nil,error.description); check(file.tracks.count==1,@"one timed-text track");
        MZSubtitleTrack *track=file.tracks[0]; check(track.trackID==7 && [track.language isEqual:@"eng"],@"track id and language");
        check(track.forced==((flag.unsignedIntValue&0x80000000)!=0),@"Apple all-forced bit");
        track.forced=YES;
        NSURL *out=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]]];
        check([file saveCopyToURL:out error:&error],error.description);
        check([[NSData dataWithContentsOfURL:source] isEqual:original],@"original preserved byte-for-byte");
        NSData *saved=[NSData dataWithContentsOfURL:out]; check(saved.length==original.length,@"sample offsets and file size unchanged");
        NSUInteger changes=0; for(NSUInteger i=0;i<original.length;i++) changes+=((const uint8_t *)original.bytes)[i]!=((const uint8_t *)saved.bytes)[i];
        check(changes<=1,@"only the high flag byte changes");
        MZSubtitleFile *reload=[[[MZSubtitleFile alloc] initWithURL:out error:&error] autorelease]; check(((MZSubtitleTrack *)reload.tracks[0]).forced,@"forced flag survives reload");
        check(![file saveCopyToURL:source error:&error],@"cannot overwrite source");
        check(![file saveCopyToURL:out error:&error],@"cannot overwrite an existing destination");
        MZSubtitleTrack *loaded=reload.tracks[0]; loaded.forced=NO;
        NSURL *clear=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]]];
        check([reload saveCopyToURL:clear error:&error],error.description);
        MZSubtitleFile *cleared=[[[MZSubtitleFile alloc] initWithURL:clear error:&error] autorelease];
        check(!((MZSubtitleTrack *)cleared.tracks[0]).forced,@"clear all-forced on reload");
    }
    for(NSData *bad in @[[NSData data],word(99),box(@"moov",word(0)),join(@[box(@"moov",[NSData data]),box(@"moov",[NSData data])]),box(@"moof",[NSData data])]) {
        [bad writeToURL:source atomically:YES]; NSError *error=nil;
        MZSubtitleFile *file=[[[MZSubtitleFile alloc] initWithURL:source error:&error] autorelease]; check(!file && error!=nil,@"malformed/fragmented files rejected");
    }
    if(argc>1) { // Optional genuine media round trip, generated by FFmpeg in run-tests.sh.
        NSURL *real=[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]]; NSError *error=nil;
        MZSubtitleFile *file=[[[MZSubtitleFile alloc] initWithURL:real error:&error] autorelease]; check(file.tracks.count==1,error.description);
        ((MZSubtitleTrack *)file.tracks[0]).forced=YES;
        check([file saveCopyToURL:[NSURL fileURLWithPath:[real.path stringByAppendingString:@".forced.mp4"]] error:&error],error.description);
    }
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL]; puts("Subtitle tests passed (16 round trips, malformed files, original preservation).");
} return 0; }
