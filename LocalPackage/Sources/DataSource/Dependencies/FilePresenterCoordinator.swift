/*
 FilePresenterCoordinator.swift
 DataSource

 Created by Index-Librorum-Prohibitorum on 2026/10/14.
 Copyright 2026 Kyome22 (Takuto Nakamura)

 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at

 http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS,
 WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 See the License for the specific language governing permissions and
 limitations under the License.
 */

import Foundation

public final class FilePresenterToken: @unchecked Sendable {
    private let presenter: FileChangePresenter
    private let coordinator: FilePresenterCoordinator
    private var stopped = false

    init(presenter: FileChangePresenter, coordinator: FilePresenterCoordinator) {
        self.presenter = presenter
        self.coordinator = coordinator
    }

    public func stop() {
        guard !stopped else { return }
        stopped = true
        coordinator.detach(presenter)
    }
}

public final class FilePresenterCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private var presenters = [FileChangePresenter]()

    public init() {}

    @discardableResult
    public func start(for url: URL, onChange: @escaping (URL) -> Void) -> FilePresenterToken {
        let presenter = FileChangePresenter(url: url, onChange: onChange, coordinator: self)
        lock.lock()
        presenters.append(presenter)
        lock.unlock()
        presenter.start()
        return FilePresenterToken(presenter: presenter, coordinator: self)
    }

    fileprivate func detach(_ presenter: FileChangePresenter) {
        lock.lock()
        defer { lock.unlock() }
        presenter.stop()
        presenters.removeAll { $0 === presenter }
    }
}

final class FileChangePresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue

    private let url: URL
    private let onChange: (URL) -> Void
    private let coordinator: FilePresenterCoordinator
    private let mainQueue: DispatchQueue
    private var didStart = false

    init(url: URL, onChange: @escaping (URL) -> Void, coordinator: FilePresenterCoordinator) {
        self.url = url
        self.onChange = onChange
        self.coordinator = coordinator
        self.presentedItemURL = url
        let queue = OperationQueue()
        queue.qualityOfService = .utility
        queue.maxConcurrentOperationCount = 1
        self.presentedItemOperationQueue = queue
        self.mainQueue = DispatchQueue.main
        super.init()
    }

    func start() {
        guard !didStart else { return }
        didStart = true
        if !FileManager.default.fileExists(atPath: url.path) {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.didStart = false
                self.onChange(self.url)
            }
            return
        }
        NSFileCoordinator.addFilePresenter(self)
    }

    func stop() {
        guard didStart else { return }
        didStart = false
        NSFileCoordinator.removeFilePresenter(self)
    }

    private func finish() {
        guard didStart else { return }
        coordinator.detach(self)
    }

    func presentedItemDidChange() {
        mainQueue.async { [weak self] in
            guard let self else { return }
            self.onChange(self.url)
        }
    }

    func presentedItemDidLose(_ version: NSFileVersion) {
        finish()
    }

    func accommodatePresentedItemDeletion(completionHandler: @escaping (any Error?) -> Void) {
        completionHandler(nil)
        finish()
    }
}
