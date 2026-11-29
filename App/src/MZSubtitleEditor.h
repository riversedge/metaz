#import <Cocoa/Cocoa.h>
@class FilesArrayController;
@interface MZSubtitleEditor : NSObject <NSTableViewDataSource, NSTableViewDelegate>
- (id)initWithTabView:(NSTabView *)tabs filesController:(FilesArrayController *)files;
@end
