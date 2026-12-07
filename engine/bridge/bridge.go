package bridge

import (
	"errors"
	"fmt"
	"os"
	"strconv"
	"sync"

	"github.com/xtls/xray-core/core"
	_ "github.com/xtls/xray-core/main/distro/all"
	_ "github.com/xtls/xray-core/main/json"
)

var (
	mu sync.Mutex
	instance *core.Instance
)

func Version() string {
	return core.Version()
}

// Start accepts a complete Xray JSON configuration and the utun descriptor
// obtained from the iOS Packet Tunnel Network Extension.
func Start(configJSON string, tunFD int) error {
	mu.Lock()
	defer mu.Unlock()

	if instance != nil {
		return errors.New("Xray is already running")
	}
	if configJSON == "" {
		return errors.New("Xray configuration is empty")
	}
	if tunFD < 0 {
		return errors.New("invalid utun file descriptor")
	}

	if err := os.Setenv("XRAY_TUN_FD", strconv.Itoa(tunFD)); err != nil {
		return fmt.Errorf("set TUN descriptor: %w", err)
	}

	running, err := core.StartInstance("json", []byte(configJSON))
	if err != nil {
		_ = os.Unsetenv("XRAY_TUN_FD")
		return fmt.Errorf("start Xray: %w", err)
	}
	instance = running
	return nil
}

func Stop() error {
	mu.Lock()
	defer mu.Unlock()

	if instance == nil {
		return nil
	}
	err := instance.Close()
	instance = nil
	_ = os.Unsetenv("XRAY_TUN_FD")
	if err != nil {
		return fmt.Errorf("stop Xray: %w", err)
	}
	return nil
}

func IsRunning() bool {
	mu.Lock()
	defer mu.Unlock()
	return instance != nil && instance.IsRunning()
}
