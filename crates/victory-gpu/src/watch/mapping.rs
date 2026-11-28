use std::ops::Range;
use std::sync::{Condvar, Mutex, MutexGuard};

pub(super) struct MappingLock {
    state: Mutex<State>,
    writer: Mutex<()>,
    changed: Condvar,
}

struct State {
    changing: Option<Range<usize>>,
    readers: Vec<Range<usize>>,
}

fn overlaps(left: &Range<usize>, right: &Range<usize>) -> bool {
    left.start.max(right.start) < left.end.min(right.end)
}

impl MappingLock {
    pub(super) const fn new() -> Self {
        Self {
            state: Mutex::new(State {
                changing: None,
                readers: Vec::new(),
            }),
            writer: Mutex::new(()),
            changed: Condvar::new(),
        }
    }

    pub(super) fn read(&self, range: Range<usize>) -> Reading<'_> {
        let state = self.state.lock().unwrap_or_else(|error| error.into_inner());
        let mut state = self
            .changed
            .wait_while(state, |state| {
                state
                    .changing
                    .as_ref()
                    .is_some_and(|changing| overlaps(changing, &range))
            })
            .unwrap_or_else(|error| error.into_inner());
        state.readers.push(range.clone());
        Reading { lock: self, range }
    }

    pub(super) fn try_read(&self, range: Range<usize>) -> Option<Reading<'_>> {
        let mut state = match self.state.try_lock() {
            Ok(state) => state,
            Err(std::sync::TryLockError::Poisoned(error)) => error.into_inner(),
            Err(std::sync::TryLockError::WouldBlock) => return None,
        };
        if state
            .changing
            .as_ref()
            .is_some_and(|changing| overlaps(changing, &range))
        {
            return None;
        }
        state.readers.push(range.clone());
        Some(Reading { lock: self, range })
    }

    pub(super) fn write(&self, range: Range<usize>) -> Remapping<'_> {
        let writer = self
            .writer
            .lock()
            .unwrap_or_else(|error| error.into_inner());
        let mut state = self.state.lock().unwrap_or_else(|error| error.into_inner());
        state.changing = Some(range.clone());
        drop(
            self.changed
                .wait_while(state, |state| {
                    state.readers.iter().any(|reader| overlaps(reader, &range))
                })
                .unwrap_or_else(|error| error.into_inner()),
        );
        Remapping {
            lock: self,
            _writer: writer,
        }
    }
}

pub(super) struct Reading<'a> {
    lock: &'a MappingLock,
    range: Range<usize>,
}

impl Drop for Reading<'_> {
    fn drop(&mut self) {
        let mut state = self
            .lock
            .state
            .lock()
            .unwrap_or_else(|error| error.into_inner());
        let index = state
            .readers
            .iter()
            .position(|range| *range == self.range)
            .expect("active mapping reader");
        state.readers.swap_remove(index);
        if state
            .changing
            .as_ref()
            .is_some_and(|changing| overlaps(changing, &self.range))
        {
            self.lock.changed.notify_all();
        }
    }
}

pub(super) struct Remapping<'a> {
    lock: &'a MappingLock,
    _writer: MutexGuard<'a, ()>,
}

impl Drop for Remapping<'_> {
    fn drop(&mut self) {
        self.lock
            .state
            .lock()
            .unwrap_or_else(|error| error.into_inner())
            .changing = None;
        self.lock.changed.notify_all();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::{Arc, mpsc};
    use std::time::Duration;

    #[test]
    fn disjoint_reads_continue_while_overlapping_reads_wait() {
        let lock = Arc::new(MappingLock::new());
        let changing = lock.write(100..200);
        let outside = lock.read(200..300);
        assert!(lock.try_read(0..100).is_some());
        assert!(lock.try_read(150..151).is_none());
        assert!(lock.try_read(0..usize::MAX).is_none());
        let (sent, received) = mpsc::channel();
        let reader = {
            let lock = lock.clone();
            std::thread::spawn(move || {
                let _reading = lock.read(100..200);
                sent.send(()).unwrap();
            })
        };
        assert!(received.recv_timeout(Duration::from_millis(30)).is_err());
        drop(changing);
        received.recv_timeout(Duration::from_secs(2)).unwrap();
        reader.join().unwrap();
        drop(outside);
    }

    #[test]
    fn pending_writer_blocks_new_overlapping_readers_until_all_old_readers_leave() {
        let lock = Arc::new(MappingLock::new());
        let first = lock.read(100..200);
        let second = lock.read(100..200);
        let (sent, received) = mpsc::channel();
        let writer = {
            let lock = lock.clone();
            std::thread::spawn(move || {
                let _changing = lock.write(150..250);
                sent.send(()).unwrap();
            })
        };
        let start = std::time::Instant::now();
        while lock.state.lock().unwrap().changing.is_none() {
            assert!(start.elapsed() < Duration::from_secs(2));
            std::thread::yield_now();
        }
        assert!(lock.try_read(150..200).is_none());
        assert!(lock.try_read(250..300).is_some());
        drop(first);
        assert!(received.recv_timeout(Duration::from_millis(30)).is_err());
        drop(second);
        received.recv_timeout(Duration::from_secs(2)).unwrap();
        writer.join().unwrap();
    }

    #[test]
    fn writers_remain_serial_even_for_disjoint_ranges() {
        let lock = Arc::new(MappingLock::new());
        let first = lock.write(0..100);
        let (sent, received) = mpsc::channel();
        let writer = {
            let lock = lock.clone();
            std::thread::spawn(move || {
                let _changing = lock.write(200..300);
                sent.send(()).unwrap();
            })
        };
        assert!(received.recv_timeout(Duration::from_millis(30)).is_err());
        drop(first);
        received.recv_timeout(Duration::from_secs(2)).unwrap();
        writer.join().unwrap();
    }
}
