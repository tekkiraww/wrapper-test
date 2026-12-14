#import "ViewController.h"
#import "AXMenuView.h"

@interface NoteEditorViewController : UIViewController <UITextViewDelegate>
@property (nonatomic, copy) NSString *noteText;
@property (nonatomic, copy) void (^onSave)(NSString *text);
@property (nonatomic, strong) UITextView *textView;
@end

@implementation NoteEditorViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.textView = [[UITextView alloc] initWithFrame:self.view.bounds];
    self.textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.textView.font = [UIFont systemFontOfSize:17];
    self.textView.text = self.noteText;
    self.textView.delegate = self;
    [self.view addSubview:self.textView];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                     target:self action:@selector(save)];
}

- (void)save {
    if (self.onSave) {
        self.onSave(self.textView.text);
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end

@interface ViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) NSMutableArray<NSString *> *notes;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) AXMenuView *menu;
@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Notes";
    self.notes = [@[@"Покупки\nмолоко, хлеб, яйца",
                    @"Список дел\nпозвонить, оплатить, встретить",
                    @"Встреча в 15:00\nпереговорка 2",
                    @"Пароль от Wi-Fi\n(спрятан ниже)"] mutableCopy];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];

    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self action:@selector(addNote)],
        [[UIBarButtonItem alloc] initWithTitle:@"Test" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(toggleMenu)],
    ];

    // Hidden trigger: long-press (2 s) on the navigation bar.
    UILongPressGestureRecognizer *press =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(secretLongPress:)];
    press.minimumPressDuration = 2.0;
    [self.navigationController.navigationBar addGestureRecognizer:press];
}

- (void)addNote {
    NSInteger idx = [self.notes count];
    [self.notes addObject:@"Новая заметка"];
    NSIndexPath *ip = [NSIndexPath indexPathForRow:idx inSection:0];
    [self.tableView insertRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationAutomatic];
}

#pragma mark - UITableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.notes.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Cell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"Cell"];
    }
    NSArray<NSString *> *lines = [self.notes[indexPath.row] componentsSeparatedByString:@"\n"];
    cell.textLabel.text = lines.firstObject;
    cell.detailTextLabel.text = lines.count > 1 ? lines[1] : @"Нет дополнительного текста";
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NoteEditorViewController *editor = [[NoteEditorViewController alloc] init];
    editor.noteText = self.notes[indexPath.row];
    editor.title = @"Заметка";
    NSInteger row = indexPath.row;
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSString *text) {
        weakSelf.notes[row] = text;
        [weakSelf.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:row inSection:0]]
                                 withRowAnimation:UITableViewRowAnimationAutomatic];
    };
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle
                                            forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        [self.notes removeObjectAtIndex:indexPath.row];
        [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    }
}

#pragma mark - Hidden trigger

- (void)secretLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) {
        return;
    }
    [self toggleMenu];
}

- (void)toggleMenu {
    if (self.menu.superview) {
        [self.menu dismiss];
        return;
    }
    if (!self.menu) {
        self.menu = [[AXMenuView alloc] init];
    }
    [self.menu present];
}

- (void)showAlert:(NSString *)text {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Notes"
                                                              message:text
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
