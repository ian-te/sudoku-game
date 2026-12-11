// Asks iOS for its rating prompt (SKStoreReviewController) on the game's behalf.
//
// GDScript has no way to call native code without a full Godot module, so the game
// asks through a URL: OS.shell_open("sudoku-review://request"). Godot's shell_open on
// iOS checks -[UIApplication canOpenURL:] and then calls -openURL:options:completionHandler:;
// this file swaps both for versions that, for the scheme sudoku-review only, show the
// system prompt instead and pass every other URL on unchanged. Without this plugin
// canOpenURL answers NO for the scheme and nothing happens.
//
// iOS decides whether the prompt actually appears (at most three times a year a user,
// never in TestFlight, always in a debug build) and shows nothing it does not want to.
// Objective-C++ (.mm) so that the init and deinit below get the C++ names Godot's
// generated dummy.cpp declares. Built by tools/ios/build_plugins.sh into
// sudoku_review.a; sudoku_review.gdip tells Godot's iOS export to link it with
// StoreKit and to call sudoku_review_init().

#import <UIKit/UIKit.h>
#import <StoreKit/StoreKit.h>
#import <objc/runtime.h>

static NSString *const kScheme = @"sudoku-review";
static BOOL (*orig_can_open)(id, SEL, NSURL *);
static void (*orig_open)(id, SEL, NSURL *, NSDictionary *, void (^)(BOOL));

static BOOL is_ours(NSURL *url) {
	return [[url.scheme lowercaseString] isEqualToString:kScheme];
}

static void ask_for_rating(void) {
	dispatch_async(dispatch_get_main_queue(), ^{
		UIWindowScene *scene = nil;
		for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
			if ([s isKindOfClass:[UIWindowScene class]] && s.activationState == UISceneActivationStateForegroundActive) {
				scene = (UIWindowScene *)s;
				break;
			}
		}
		if (scene) {
			[SKStoreReviewController requestReviewInScene:scene];
		}
	});
}

static BOOL sq_can_open(id self, SEL _cmd, NSURL *url) {
	if (is_ours(url)) {
		return YES;
	}
	return orig_can_open(self, _cmd, url);
}

static void sq_open(id self, SEL _cmd, NSURL *url, NSDictionary *options, void (^done)(BOOL)) {
	if (is_ours(url)) {
		ask_for_rating();
		if (done) {
			done(YES);
		}
		return;
	}
	orig_open(self, _cmd, url, options, done);
}

static void sq_swap(SEL sel, IMP ours, IMP *orig) {
	Method m = class_getInstanceMethod([UIApplication class], sel);
	if (m) {
		*orig = method_setImplementation(m, ours);
	}
}

void sudoku_review_init(void) {
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		sq_swap(@selector(canOpenURL:), (IMP)sq_can_open, (IMP *)&orig_can_open);
		sq_swap(@selector(openURL:options:completionHandler:), (IMP)sq_open, (IMP *)&orig_open);
	});
}

void sudoku_review_deinit(void) {
}
