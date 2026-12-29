TARGET_NAME := DominoAssistant.dylib
BUILD_DIR   := build

SDK := $(shell xcrun --sdk iphoneos --show-sdk-path)
CC  := xcrun --sdk iphoneos clang

ARCH_FLAGS   := -target arm64-apple-ios14.0 -isysroot $(SDK)
COMMON_FLAGS := $(ARCH_FLAGS) -fobjc-arc -O2 -Wall -Wextra -Wno-unused-parameter
FRAMEWORKS   := -framework UIKit -framework Foundation -framework JavaScriptCore -framework CoreGraphics
LDFLAGS      := -dynamiclib $(ARCH_FLAGS) -install_name @rpath/$(TARGET_NAME) $(FRAMEWORKS) -lc++

OBJC_OBJS   := $(BUILD_DIR)/OverlayWindow.o $(BUILD_DIR)/ScreenScanner.o $(BUILD_DIR)/Tweak.o \
               $(BUILD_DIR)/DominoV2Types.o $(BUILD_DIR)/DominoV2Calibration.o $(BUILD_DIR)/DominoV2TileRecognizer.o
OBJCXX_OBJS := $(BUILD_DIR)/DominoEngine.o
ALL_OBJS    := $(OBJC_OBJS) $(OBJCXX_OBJS)

.PHONY: all clean sign

all: $(TARGET_NAME) sign

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(BUILD_DIR)/DominoEngine.o: DominoEngine.m DominoEngine.h EngineJS.h | $(BUILD_DIR)
	$(CC) $(COMMON_FLAGS) -x objective-c++ -std=c++17 -c $< -o $@

$(BUILD_DIR)/OverlayWindow.o: OverlayWindow.m OverlayWindow.h DominoEngine.h ScreenScanner.h | $(BUILD_DIR)
	$(CC) $(COMMON_FLAGS) -c $< -o $@

$(BUILD_DIR)/ScreenScanner.o: ScreenScanner.m ScreenScanner.h | $(BUILD_DIR)
	$(CC) $(COMMON_FLAGS) -c $< -o $@

$(BUILD_DIR)/Tweak.o: Tweak.m DominoEngine.h OverlayWindow.h | $(BUILD_DIR)
	$(CC) $(COMMON_FLAGS) -c $< -o $@

$(BUILD_DIR)/DominoV2Types.o: DominoV2Types.m DominoV2Types.h | $(BUILD_DIR)
	$(CC) $(COMMON_FLAGS) -c $< -o $@

$(BUILD_DIR)/DominoV2Calibration.o: DominoV2Calibration.m DominoV2Calibration.h DominoV2Types.h | $(BUILD_DIR)
	$(CC) $(COMMON_FLAGS) -c $< -o $@

$(BUILD_DIR)/DominoV2TileRecognizer.o: DominoV2TileRecognizer.m DominoV2TileRecognizer.h DominoV2Calibration.h DominoV2Types.h | $(BUILD_DIR)
	$(CC) $(COMMON_FLAGS) -c $< -o $@

$(TARGET_NAME): $(ALL_OBJS)
	$(CC) $(LDFLAGS) $(ALL_OBJS) -o $@

sign: $(TARGET_NAME)
	@if command -v ldid >/dev/null 2>&1; then \
		ldid -S $(TARGET_NAME); \
	else \
		codesign -f -s - $(TARGET_NAME); \
	fi

clean:
	rm -rf $(BUILD_DIR) $(TARGET_NAME)
