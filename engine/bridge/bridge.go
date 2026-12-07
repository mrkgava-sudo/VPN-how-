package bridge

import (
	"errors"
	"fmt"
	"sync"

	"github.com/xtls/xray-core/core"
	_ "github.com/xtls/xray-core/main/distro/all"
)

var (
	mu sync.Mutex
	instance *core.Instance
)

// Start launches Xray from a complete JSON configuration.
// Packet routing is intentionally handled by a separate iOS packet adapter.
func Start(configJSON string) error {
	mu.Lock()
	defer mu.Unlock()

	if instance != nil {
		return errors.New("Xray is already running")
	}
	if configJSON == "" {
		return errors.New("Xray configuration is empty")
	}

	running, err := core.StartInstance("json", []byte(configJSON))
	if err != nil {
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
