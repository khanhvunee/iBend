#import "PitchBendViewController.h"
#import "PitchBendWheelView.h"
#import "MIDIEngine.h"

@interface PitchBendViewController () <PitchBendWheelViewDelegate, IBendEngineDelegate>
@property (nonatomic, strong) PitchBendWheelView *wheelView;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIView *statusDot;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, strong) UIButton *springButton;
@property (nonatomic, strong) UIButton *channelButton;
@property (nonatomic, strong) UIButton *touchModeButton;
@property (nonatomic, strong) UIButton *probeButton;
@end

@implementation PitchBendViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.039 green:0.043 blue:0.055 alpha:1.0];

    [MIDIEngine sharedEngine].delegate = self;

    [self setupUI];
    [self refreshLabelsForValue:0.0];
    [self midiEngineDidUpdateConnectionState:[MIDIEngine sharedEngine].connectionState
                                      detail:([MIDIEngine sharedEngine].connectionState == IBendConnectionStateUSBMuxConnected)
                                             ? @"USB Ready (<2ms)"
                                             : @"Plug USB & run iBendBridge"];
}

- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures {
    return UIRectEdgeAll;
}

- (BOOL)prefersHomeIndicatorAutoHidden {
    return YES;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)setupUI {
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;

    // Top compact studio HUD bar
    UIView *hudBar = [[UIView alloc] init];
    hudBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:hudBar];

    // Connection status pill
    UIView *statusPill = [[UIView alloc] init];
    statusPill.translatesAutoresizingMaskIntoConstraints = NO;
    statusPill.backgroundColor = [UIColor colorWithRed:0.09 green:0.11 blue:0.15 alpha:1.0];
    statusPill.layer.cornerRadius = 14.0;
    statusPill.layer.borderWidth = 1.0;
    statusPill.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.08].CGColor;
    [hudBar addSubview:statusPill];

    self.statusDot = [[UIView alloc] init];
    self.statusDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusDot.layer.cornerRadius = 4.5;
    self.statusDot.backgroundColor = [UIColor systemOrangeColor];
    [statusPill addSubview:self.statusDot];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.font = [UIFont monospacedSystemFontOfSize:11.5 weight:UIFontWeightSemibold];
    self.statusLabel.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
    self.statusLabel.text = @"USB WAIT";
    [statusPill addSubview:self.statusLabel];

    // Live Bend Value Readout
    self.valueLabel = [[UILabel alloc] init];
    self.valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.valueLabel.font = [UIFont monospacedDigitSystemFontOfSize:22.0 weight:UIFontWeightBold];
    self.valueLabel.textAlignment = NSTextAlignmentRight;
    self.valueLabel.textColor = [UIColor colorWithRed:0.0 green:0.88 blue:1.0 alpha:1.0];
    [hudBar addSubview:self.valueLabel];

    // Quick Controls Row
    UIStackView *controlsRow = [[UIStackView alloc] init];
    controlsRow.translatesAutoresizingMaskIntoConstraints = NO;
    controlsRow.axis = UILayoutConstraintAxisHorizontal;
    controlsRow.spacing = 8.0;
    controlsRow.distribution = UIStackViewDistributionFillProportionally;
    [self.view addSubview:controlsRow];

    self.springButton = [self makePillButtonWithTitle:@"SPRING: ON" action:@selector(toggleSpring)];
    self.touchModeButton = [self makePillButtonWithTitle:@"TOUCH: REL" action:@selector(toggleTouchMode)];
    self.channelButton = [self makePillButtonWithTitle:@"CH 1" action:@selector(cycleChannel)];
    self.probeButton = [self makePillButtonWithTitle:@"USB GADGET" action:@selector(openUSBProbe)];

    [controlsRow addArrangedSubview:self.springButton];
    [controlsRow addArrangedSubview:self.touchModeButton];
    [controlsRow addArrangedSubview:self.channelButton];
    [controlsRow addArrangedSubview:self.probeButton];

    // Fullscreen 2-Way Pitch Bend Wheel
    self.wheelView = [[PitchBendWheelView alloc] init];
    self.wheelView.translatesAutoresizingMaskIntoConstraints = NO;
    self.wheelView.delegate = self;
    [self.view addSubview:self.wheelView];

    [NSLayoutConstraint activateConstraints:@[
        [hudBar.topAnchor constraintEqualToAnchor:safe.topAnchor constant:6.0],
        [hudBar.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:18.0],
        [hudBar.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-18.0],
        [hudBar.heightAnchor constraintEqualToConstant:36.0],

        [statusPill.leadingAnchor constraintEqualToAnchor:hudBar.leadingAnchor],
        [statusPill.centerYAnchor constraintEqualToAnchor:hudBar.centerYAnchor],
        [statusPill.heightAnchor constraintEqualToConstant:28.0],

        [self.statusDot.leadingAnchor constraintEqualToAnchor:statusPill.leadingAnchor constant:10.0],
        [self.statusDot.centerYAnchor constraintEqualToAnchor:statusPill.centerYAnchor],
        [self.statusDot.widthAnchor constraintEqualToConstant:9.0],
        [self.statusDot.heightAnchor constraintEqualToConstant:9.0],

        [self.statusLabel.leadingAnchor constraintEqualToAnchor:self.statusDot.trailingAnchor constant:7.0],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:statusPill.trailingAnchor constant:-11.0],
        [self.statusLabel.centerYAnchor constraintEqualToAnchor:statusPill.centerYAnchor],

        [self.valueLabel.trailingAnchor constraintEqualToAnchor:hudBar.trailingAnchor],
        [self.valueLabel.centerYAnchor constraintEqualToAnchor:hudBar.centerYAnchor],

        [controlsRow.topAnchor constraintEqualToAnchor:hudBar.bottomAnchor constant:8.0],
        [controlsRow.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:18.0],
        [controlsRow.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-18.0],
        [controlsRow.heightAnchor constraintEqualToConstant:32.0],

        [self.wheelView.topAnchor constraintEqualToAnchor:controlsRow.bottomAnchor constant:6.0],
        [self.wheelView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [self.wheelView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [self.wheelView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8.0]
    ]];
}

- (UIButton *)makePillButtonWithTitle:(NSString *)title action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor colorWithWhite:0.86 alpha:1.0] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont monospacedSystemFontOfSize:11.0 weight:UIFontWeightBold];
    btn.backgroundColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.16 alpha:1.0];
    btn.layer.cornerRadius = 10.0;
    btn.layer.borderWidth = 1.0;
    btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.08].CGColor;
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

#pragma mark - Actions

- (void)toggleSpring {
    BOOL next = !self.wheelView.springBackEnabled;
    self.wheelView.springBackEnabled = next;
    [self.springButton setTitle:next ? @"SPRING: ON" : @"HOLD: ON" forState:UIControlStateNormal];
    if (next) {
        [self.wheelView resetToCenterAnimated:YES];
    }
}

- (void)toggleTouchMode {
    BOOL next = !self.wheelView.relativeTouchEnabled;
    self.wheelView.relativeTouchEnabled = next;
    [self.touchModeButton setTitle:next ? @"TOUCH: REL" : @"TOUCH: ABS" forState:UIControlStateNormal];
}

- (void)cycleChannel {
    uint8_t next = ([MIDIEngine sharedEngine].midiChannel + 1) % 16;
    [MIDIEngine sharedEngine].midiChannel = next;
    [self.channelButton setTitle:[NSString stringWithFormat:@"CH %u", next + 1] forState:UIControlStateNormal];
    [[MIDIEngine sharedEngine] sendNormalizedPitchBend:self.wheelView.value force:YES];
}

- (void)openUSBProbe {
    NSString *report = [[MIDIEngine sharedEngine] runUSBGadgetProbe];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"USB MIDI Gadget Probe (iOS)"
                                                                   message:report
                                                            preferredStyle:UIAlertControllerStyleAlert];

    BOOL isGadgetOn = [MIDIEngine sharedEngine].experimentalGadgetEnabled;
    [alert addAction:[UIAlertAction actionWithTitle:isGadgetOn ? @"Disable Experimental Gadget" : @"Try Activate USB Gadget"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction * _Nonnull action) {
        [MIDIEngine sharedEngine].experimentalGadgetEnabled = !isGadgetOn;
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - PitchBendWheelViewDelegate

- (void)pitchBendWheel:(PitchBendWheelView *)wheel didChangeValue:(double)value isFinal:(BOOL)isFinal {
    [[MIDIEngine sharedEngine] sendNormalizedPitchBend:value force:isFinal];
    [self refreshLabelsForValue:value];
}

- (void)refreshLabelsForValue:(double)value {
    int pct = (int)llround(value * 100.0);
    if (pct == 0) {
        self.valueLabel.text = @"0%  (8192)";
        self.valueLabel.textColor = [UIColor colorWithWhite:0.75 alpha:1.0];
    } else if (pct > 0) {
        self.valueLabel.text = [NSString stringWithFormat:@"+%d%%  (%u)", pct, [MIDIEngine sharedEngine].lastPitchBend14];
        self.valueLabel.textColor = [UIColor colorWithRed:0.0 green:0.88 blue:1.0 alpha:1.0];
    } else {
        self.valueLabel.text = [NSString stringWithFormat:@"%d%%  (%u)", pct, [MIDIEngine sharedEngine].lastPitchBend14];
        self.valueLabel.textColor = [UIColor colorWithRed:1.0 green:0.54 blue:0.05 alpha:1.0];
    }
}

#pragma mark - IBendEngineDelegate

- (void)midiEngineDidUpdateConnectionState:(IBendConnectionState)state detail:(NSString *)detail {
    switch (state) {
        case IBendConnectionStateUSBGadgetActive:
            self.statusDot.backgroundColor = [UIColor colorWithRed:0.0 green:0.88 blue:1.0 alpha:1.0];
            self.statusLabel.text = @"GADGET OK";
            break;
        case IBendConnectionStateUSBMuxConnected:
            self.statusDot.backgroundColor = [UIColor colorWithRed:0.18 green:0.88 blue:0.42 alpha:1.0];
            self.statusLabel.text = @"USB READY";
            break;
        case IBendConnectionStateWaiting:
        default:
            self.statusDot.backgroundColor = [UIColor colorWithRed:1.0 green:0.65 blue:0.12 alpha:1.0];
            self.statusLabel.text = @"USB WAIT";
            break;
    }
}

@end
