#import "MZSubtitleEditor.h"
#import "MZSubtitleFile.h"
#import "FilesArrayController.h"
#import <MetaZKit/MetaEdits.h>

@implementation MZSubtitleEditor {
    FilesArrayController *_files;
    MZSubtitleFile *_file;
    NSTableView *_table;
    NSTextField *_status;
    NSButton *_save;
    NSView *_view;
}
- (NSButton *)button:(NSString *)title action:(SEL)action x:(CGFloat)x width:(CGFloat)width {
    NSButton *button=[[[NSButton alloc] initWithFrame:NSMakeRect(x,238,width,32)] autorelease];
    button.title=title; button.bezelStyle=NSBezelStyleRounded; button.target=self; button.action=action;
    button.autoresizingMask=NSViewMinYMargin; [_view addSubview:button]; return button;
}
- (id)initWithTabView:(NSTabView *)tabs filesController:(FilesArrayController *)files {
    self=[super init]; if(!self) return nil;
    _files=[files retain];
    NSTabViewItem *tab=[[[NSTabViewItem alloc] initWithIdentifier:@"subtitles"] autorelease]; tab.label=@"Subtitles";
    NSRect bounds=tabs.contentRect; bounds.origin=NSZeroPoint;
    _view=[[NSView alloc] initWithFrame:NSMakeRect(0,0,MAX(bounds.size.width,390),MAX(bounds.size.height,300))];
    [self button:@"Use Selected File" action:@selector(useSelected:) x:12 width:145];
    [self button:@"Open File…" action:@selector(openFile:) x:165 width:110];
    _save=[[self button:@"Save Copy…" action:@selector(saveCopy:) x:283 width:105] retain]; _save.enabled=NO;
    _status=[[NSTextField wrappingLabelWithString:@"Open an MP4/M4V file to inspect its timed-text subtitle tracks."] retain];
    _status.frame=NSMakeRect(16,178,_view.bounds.size.width-32,52);
    _status.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin; [_view addSubview:_status];
    NSScrollView *scroll=[[[NSScrollView alloc] initWithFrame:NSMakeRect(16,65,_view.bounds.size.width-32,105)] autorelease];
    scroll.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable; scroll.hasVerticalScroller=YES;
    _table=[[NSTableView alloc] initWithFrame:scroll.bounds]; _table.delegate=self; _table.dataSource=self;
    NSArray *ids=@[@"track",@"language",@"forced",@"samples"];
    NSArray *labels=@[@"Track",@"Language",@"Force Entire Track",@"Some Forced Flag"];
    for(NSUInteger i=0;i<ids.count;i++) {
        NSTableColumn *col=[[[NSTableColumn alloc] initWithIdentifier:ids[i]] autorelease];
        col.title=labels[i]; col.width=i>1 ? 130:65; col.editable=i==2;
        if(i==2) { NSButtonCell *cell=[[[NSButtonCell alloc] init] autorelease]; [cell setButtonType:NSButtonTypeSwitch]; cell.title=@""; col.dataCell=cell; }
        [_table addTableColumn:col];
    }
    scroll.documentView=_table; [_view addSubview:scroll];
    NSTextField *help=[NSTextField wrappingLabelWithString:@"Changes are saved to a new copy without re-encoding. “Force Entire Track” makes every subtitle forced. Per-sample forced markers are preserved; clearing the checkbox does not remove those markers. Bitmap subtitles and OCR are not supported."];
    help.frame=NSMakeRect(16,8,_view.bounds.size.width-32,52); help.font=[NSFont systemFontOfSize:11]; help.autoresizingMask=NSViewWidthSizable; [_view addSubview:help];
    // Anchor to the tab edges so the editor fills both small and maximized windows.
    NSButton *selected=_view.subviews[0], *open=_view.subviews[1];
    for(NSView *child in _view.subviews) child.translatesAutoresizingMaskIntoConstraints=NO;
    [NSLayoutConstraint activateConstraints:@[
        [selected.leadingAnchor constraintEqualToAnchor:_view.leadingAnchor constant:12],
        [selected.topAnchor constraintEqualToAnchor:_view.topAnchor constant:16],
        [selected.widthAnchor constraintEqualToConstant:145],
        [open.leadingAnchor constraintEqualToAnchor:selected.trailingAnchor constant:8],
        [open.centerYAnchor constraintEqualToAnchor:selected.centerYAnchor],
        [open.widthAnchor constraintEqualToConstant:110],
        [_save.leadingAnchor constraintEqualToAnchor:open.trailingAnchor constant:8],
        [_save.centerYAnchor constraintEqualToAnchor:selected.centerYAnchor],
        [_save.widthAnchor constraintEqualToConstant:105],
        [_status.leadingAnchor constraintEqualToAnchor:_view.leadingAnchor constant:16],
        [_status.trailingAnchor constraintEqualToAnchor:_view.trailingAnchor constant:-16],
        [_status.topAnchor constraintEqualToAnchor:selected.bottomAnchor constant:12],
        [scroll.topAnchor constraintEqualToAnchor:_status.bottomAnchor constant:12],
        [scroll.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:_status.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:help.topAnchor constant:-12],
        [help.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [help.trailingAnchor constraintEqualToAnchor:_status.trailingAnchor],
        [help.bottomAnchor constraintEqualToAnchor:_view.bottomAnchor constant:-12]
    ]];
    tab.view=_view; [tabs addTabViewItem:tab];
    return self;
}
- (void)loadURL:(NSURL *)url {
    NSError *error=nil;
    MZSubtitleFile *file=[[MZSubtitleFile alloc] initWithURL:url error:&error];
    if(!file) { [NSApp presentError:error]; return; }
    [_file release]; _file=file; [_table reloadData]; _save.enabled=_file.tracks.count>0;
    _status.stringValue=[NSString stringWithFormat:@"%@ — %lu editable timed-text track(s).%@",url.lastPathComponent,(unsigned long)_file.tracks.count,
        _file.tracks.count ? @"" : @" No supported tx3g subtitles found."];
}
- (void)openFile:(id)sender {
    NSOpenPanel *panel=[NSOpenPanel openPanel]; panel.allowedFileTypes=@[@"mp4",@"m4v",@"mov"]; panel.allowsMultipleSelection=NO;
    if([panel runModal]==NSModalResponseOK) [self loadURL:panel.URL];
}
- (void)useSelected:(id)sender {
    NSArray *selected=[_files selectedObjects];
    if(selected.count!=1) { _status.stringValue=@"Select exactly one file in the file list, or use Open File…."; return; }
    MetaEdits *edit=selected.firstObject;
    [self loadURL:[NSURL fileURLWithPath:[edit loadedFileName]]];
}
- (void)saveCopy:(id)sender {
    NSSavePanel *panel=[NSSavePanel savePanel]; panel.allowedFileTypes=@[_file.url.pathExtension];
    panel.nameFieldStringValue=[NSString stringWithFormat:@"%@-subtitles.%@",[_file.url.lastPathComponent stringByDeletingPathExtension],_file.url.pathExtension];
    if([panel runModal]!=NSModalResponseOK) return;
    // A private model snapshot lets the user continue editing while the file is copied.
    NSError *error=nil;
    MZSubtitleFile *snapshot=[[MZSubtitleFile alloc] initWithURL:_file.url error:&error];
    if(!snapshot) { [NSApp presentError:error]; return; }
    if(snapshot.tracks.count!=_file.tracks.count) { [snapshot release]; _status.stringValue=@"The source changed. Reload it before saving."; return; }
    for(NSUInteger i=0;i<snapshot.tracks.count;i++) {
        MZSubtitleTrack *before=_file.tracks[i], *after=snapshot.tracks[i];
        if(before.trackID!=after.trackID) { [snapshot release]; _status.stringValue=@"The source changed. Reload it before saving."; return; }
        after.forced=before.forced;
    }
    NSURL *destination=[panel.URL copy]; _save.enabled=NO; _status.stringValue=@"Saving subtitle copy…";
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        NSError *failure=nil; BOOL ok=[snapshot saveCopyToURL:destination error:&failure];
        [failure retain];
        dispatch_async(dispatch_get_main_queue(), ^{
            _save.enabled=_file.tracks.count>0;
            if(ok) _status.stringValue=[NSString stringWithFormat:@"Saved %@. Original file preserved.",destination.lastPathComponent];
            else [NSApp presentError:failure];
            [failure release]; [snapshot release]; [destination release];
        });
    });
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView { return _file.tracks.count; }
- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    MZSubtitleTrack *track=_file.tracks[row];
    if([column.identifier isEqual:@"track"]) return @(track.trackID);
    if([column.identifier isEqual:@"language"]) return track.language;
    if([column.identifier isEqual:@"forced"]) return @(track.forced);
    return track.hasForcedSamples ? @"Set" : @"Not set";
}
- (void)tableView:(NSTableView *)tableView setObjectValue:(id)value forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if([column.identifier isEqual:@"forced"]) ((MZSubtitleTrack *)_file.tracks[row]).forced=[value boolValue];
}
- (void)dealloc { [_files release]; [_file release]; [_table release]; [_status release]; [_save release]; [_view release]; [super dealloc]; }
@end
