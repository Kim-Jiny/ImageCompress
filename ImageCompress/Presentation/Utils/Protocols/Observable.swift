//
//  Observable.swift
//  ImageCompress
//
//  Created by 김미진 on 10/8/24.
//

import Foundation

/// 값 변경을 관찰 가능한 박스 타입
///
/// - 내부 상태는 `NSRecursiveLock`으로 보호되어 어느 스레드에서 접근해도 안전하다.
/// - 관찰 블록은 항상 메인 스레드에서 실행된다. (관찰자는 모두 UI 갱신 목적)
/// - 해제된 관찰자는 통지 시점에 자동으로 정리된다.
final class Observable<Value> {

    private struct Observer {
        weak var owner: AnyObject?
        let block: (Value) -> Void
    }

    private let lock = NSRecursiveLock()
    private var observers: [Observer] = []
    private var storage: Value

    var value: Value {
        get {
            lock.lock()
            defer { lock.unlock() }
            return storage
        }
        set {
            lock.lock()
            storage = newValue
            // 해제된 관찰자를 정리하면서 통지 대상 스냅샷을 만든다.
            observers.removeAll { $0.owner == nil }
            let targets = observers
            lock.unlock()

            for target in targets {
                deliver(target.block, newValue)
            }
        }
    }

    init(_ value: Value) {
        self.storage = value
    }

    func observe(on observer: AnyObject, observerBlock: @escaping (Value) -> Void) {
        lock.lock()
        observers.append(Observer(owner: observer, block: observerBlock))
        let current = storage
        lock.unlock()

        deliver(observerBlock, current)
    }

    func remove(observer: AnyObject) {
        lock.lock()
        defer { lock.unlock() }
        observers.removeAll { $0.owner === observer || $0.owner == nil }
    }

    private func deliver(_ block: @escaping (Value) -> Void, _ value: Value) {
        if Thread.isMainThread {
            block(value)
        } else {
            DispatchQueue.main.async { block(value) }
        }
    }
}
