SystemInfoKit 8.1.0, upstream commit 271bd3a558aee756d150fdc7a1bc21489c4560b7. Apache-2.0.
https://github.com/Kyome22/SystemInfoKit

Only SystemInfoObserver scheduling is customized: newly enabled metrics are sampled
without waiting for the timer, while disabled metrics remain idle.
