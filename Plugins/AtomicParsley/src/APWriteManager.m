//
//  APWriteManager.m
//  MetaZ
//
//  Created by Brian Olsen on 29/09/09.
//  Copyright 2009 Maven-Group. All rights reserved.
//

#import "APWriteManager.h"

@implementation APSubtitleWriteTask {
    NSURL *_sourceURL, *_metadataURL, *_outputURL;
    NSDictionary *_settings;
    BOOL _expectsOutput;
}
- (instancetype)initWithEdits:(MetaEdits *)edits metadataURL:(NSURL *)metadataURL expectsMetadataOutput:(BOOL)expectsOutput {
    if((self=[super init])) {
        _sourceURL=[[NSURL fileURLWithPath:edits.loadedFileName] retain];
        _outputURL=[[NSURL fileURLWithPath:edits.savedTempFileName] retain];
        _metadataURL=[metadataURL copy];
        _settings=[edits.subtitleEdits copy];
        _expectsOutput=expectsOutput;
    }
    return self;
}
- (void)main {
    @autoreleasepool {
        NSError *error=nil;
        if(_settings[@"inputError"]) {
            self.error=[NSError errorWithDomain:@"MetaZ.Subtitles" code:1 userInfo:@{NSLocalizedDescriptionKey:_settings[@"inputError"]}];
            return;
        }
        if(![MZSubtitleFile sourceURL:_sourceURL matchesPendingEdits:_settings error:&error]) {
            self.error=error;
            return;
        }
        // AtomicParsley can legitimately produce no file when no tags changed.
        BOOL hasMetadataOutput=[[NSFileManager defaultManager] fileExistsAtPath:_metadataURL.path];
        NSURL *input=(_expectsOutput || hasMetadataOutput) ? _metadataURL : _sourceURL;
        MZSubtitleFile *file=[[[MZSubtitleFile alloc] initWithURL:input error:&error] autorelease];
        if(!file || ![file applyPendingEdits:_settings error:&error] || ![file saveCopyToURL:_outputURL error:&error])
            self.error=error;
    }
}
- (void)dealloc {
    [_sourceURL release]; [_metadataURL release]; [_outputURL release]; [_settings release]; [super dealloc];
}
@end

@implementation APChapterWriteTask

+ (id)taskWithFileName:(NSString *)fileName chaptersFile:(NSString *)chaptersFile
{
    return [[[self alloc] initWithFileName:fileName chaptersFile:chaptersFile] autorelease];
}

- (id)initWithFileName:(NSString *)fileName chaptersFile:(NSString *)theChaptersFile
{
    self = [super init];
    if(self)
    {
        chaptersFile = [theChaptersFile retain];
        if([chaptersFile length] == 0)
            [self setArguments:[NSArray arrayWithObjects:@"-r", fileName, nil]];
        else
            [self setArguments:[NSArray arrayWithObjects:@"--import", chaptersFile, fileName, nil]];

    }
    return self;
}

- (void)taskTerminatedWithStatus:(int)status
{
    NSError* tempError = nil;
    NSFileManager* mgr = [NSFileManager manager];
    if([chaptersFile length]>0)
    {
        if(![mgr removeItemAtPath:chaptersFile error:&tempError])
        {
            MZLoggerError(@"Failed to remove temp chapters file %@", [tempError localizedDescription]);
            tempError = nil;
        }
    }
    
    [self setErrorFromStatus:status];
    self.executing = NO;
    self.finished = YES;
}

@end


@implementation APWriteOperationsController

+ (id)controllerWithProvider:(AtomicParsleyPlugin *)provider
                    delegate:(id<MZDataWriteDelegate>)delegate
                       edits:(MetaEdits *)edits
{
    return [[[self alloc] initWithProvider:provider delegate:delegate edits:edits] autorelease];
}

- (id)initWithProvider:(AtomicParsleyPlugin *)theProvider
              delegate:(id<MZDataWriteDelegate>)theDelegate
                 edits:(MetaEdits *)theEdits
{
    self = [super init];
    if(self)
    {
        provider = [theProvider retain];
        delegate = [theDelegate retain];
        edits = [theEdits retain];
    }
    return self;
}

- (void)operationsFinished
{
    if(_intermediateMetadataURL) [[NSFileManager defaultManager] removeItemAtURL:_intermediateMetadataURL error:NULL];
    if(self.error || self.cancelled)
    {
        if([delegate respondsToSelector:@selector(dataProvider:controller:writeCanceledForEdits:error:)])
            [delegate dataProvider:provider controller:self writeCanceledForEdits:edits error:error];
    }
    else
    {
        if([delegate respondsToSelector:@selector(dataProvider:controller:writeFinishedForEdits:)])
            [delegate dataProvider:provider controller:self writeFinishedForEdits:edits];
    }

    [provider removeWriteManager:self];
}

- (void)dealloc
{
    [_intermediateMetadataURL release];
    [edits release];
    [provider release];
    [delegate release];
    [super dealloc];
}

- (void)notifyPercent:(int)percent
{
    if([delegate respondsToSelector:@selector(dataProvider:controller:writeFinishedForEdits:percent:)])
        [delegate dataProvider:provider controller:self writeFinishedForEdits:edits percent:percent];
}

@end


@implementation APMainWriteTask

+ (id)taskWithController:(APWriteOperationsController*)controller
             pictureFile:(NSString *)file
{
    return [[[self alloc] initWithController:controller pictureFile:file] autorelease];
}

- (id)initWithController:(APWriteOperationsController*)theController
             pictureFile:(NSString *)file;
{
    self = [super init];
    if(self)
    {
        controller = [theController retain];
        pictureFile = [file retain];
        progressOutput = [[NSMutableString alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [controller release];
    [pictureFile release];
    [progressOutput release];
    [super dealloc];
}

- (void)setupStandardOutput
{
    [self setStandardOutput:[NSPipe pipe]];
    NSFileHandle *handle=[[self standardOutput] fileHandleForReading];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(standardOutputGotData:)
                                               name:NSFileHandleReadCompletionNotification object:handle];
    [handle readInBackgroundAndNotifyForModes:@[NSRunLoopCommonModes]];
}

- (void)consumeProgressData:(NSData *)data
{
    // Pipe reads may split a percentage, or contain many CR-delimited updates.
    NSString *text=[[[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding] autorelease];
    if(text) [progressOutput appendString:text];
    NSCharacterSet *ends=[NSCharacterSet characterSetWithCharactersInString:@"\r\n"];
    NSRange end;
    while((end=[progressOutput rangeOfCharacterFromSet:ends]).location!=NSNotFound) {
        NSString *line=[progressOutput substringToIndex:end.location];
        [progressOutput deleteCharactersInRange:NSMakeRange(0,end.location+1)];
        static NSRegularExpression *pattern=nil;
        if(!pattern) pattern=[[NSRegularExpression alloc] initWithPattern:@"^\\s*Progress:[^\\r\\n]*?([0-9]+)%" options:0 error:NULL];
        NSTextCheckingResult *match=[pattern firstMatchInString:line options:0 range:NSMakeRange(0,line.length)];
        if(match) {
            int percent=[[line substringWithRange:[match rangeAtIndex:1]] intValue];
            if(percent>=0 && percent<=100 && MIN(percent,99)>lastPercent) {
                // Chapter validation and publishing still follow the helper's write.
                lastPercent=MIN(percent,99);
                [controller notifyPercent:lastPercent];
            }
        }
    }
    // Bound retained diagnostic text even if a helper emits an unterminated line.
    if(progressOutput.length>8192) [progressOutput deleteCharactersInRange:NSMakeRange(0,progressOutput.length-8192)];
}

- (void)taskTerminatedWithStatus:(int)status
{
    [self consumeProgressData:[@"\n" dataUsingEncoding:NSASCIIStringEncoding]];
    NSError* tempError = nil;
    NSFileManager* mgr = [NSFileManager manager];

    if(pictureFile)
    {
        if(![mgr removeItemAtPath:pictureFile error:&tempError])
        {
            MZLoggerError(@"Failed to remove temp picture file %@", [tempError localizedDescription]);
            tempError = nil;
        }
    }
    
    [self setErrorFromStatus:status];
    self.executing = NO;
    self.finished = YES;
}

- (void)standardOutputGotData:(NSNotification *)note
{
    if(self.finished)
        return;
    NSData* data = [[note userInfo]
            objectForKey:NSFileHandleNotificationDataItem];
    [self consumeProgressData:data];
        
    if([task isRunning])
    {
        [[[task standardOutput] fileHandleForReading]
            readInBackgroundAndNotifyForModes:@[NSRunLoopCommonModes]];
    }
}

@end
