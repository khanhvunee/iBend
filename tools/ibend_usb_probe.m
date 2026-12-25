#import <Foundation/Foundation.h>
#import "USBGadgetTransport.h"

int main(int argc, char *argv[]) {
    @autoreleasepool {
        USBGadgetTransport *transport = [[USBGadgetTransport alloc] init];
        NSString *report = [transport runDiagnosticProbe];
        printf("%s", [report UTF8String]);

        if (argc > 1 && strcmp(argv[1], "--activate") == 0) {
            printf("\nAttempting experimental activation...\n");
            BOOL ok = [transport attemptActivate];
            printf("Activation result: %s\n", ok ? "SUCCESS" : "UNSUPPORTED/DENIED");
            if (ok) {
                printf("Press Enter to restore USB defaults and exit...\n");
                getchar();
                [transport deactivate];
            }
        }
    }
    return 0;
}
