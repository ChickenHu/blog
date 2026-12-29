---
title: "🥵你带锁了吗（一）"
description: ""
date: 2026-12-29T22:02:59+08:00
image: "cover.png"
categories: ["Dev"]
tags: ["C++"]
draft: false
weight: 1
slug: "cpp-lock-stuff-part1"
---

## 为什么需要锁
~~（此锁非彼锁）~~ 在多线程编程中，非常容易遇到一种冲突：假如多个线程想要同时访问同一个变量，究竟是谁先谁后呢？这可不是一个小问题，让我们看看下面这份代码。
```cpp
#include <bits/stdc++.h>
using namespace std;

class Counter {
	public:
	Counter() : count_(0) {}
	void increment() {
		count_++;
	}
	long value() const { return count_; }

	private:
	long count_;
};

constexpr int kThreads = 10;
constexpr int kItersPerThread = 1000000;

int main() {
	Counter counter;
	vector<thread> threads;
	for (int i = 0; i < kThreads; ++i)
		threads.emplace_back([&] {
			for (int j = 0; j < kItersPerThread; ++j)
				counter.increment();
		});
	for (auto &t : threads)
		t.join();
	cout << counter.value() << "\n";
	return 0;
}
```
在这份代码中，我们定义了一个`Counter`类，类中包含成员`counter_`并提供了一个`increment`方法，用于让`counter_`自增。在主函数中我们尝试使用`kThreads`个线程，每个线程又调用`kItersPerThread`次`counter.increment()`。看上去这个程序的输出应该是10000000……吧？
```bash
chickiehu@Chickiehu-DESK:~/DEV/lock$ ./test1
1238800
chickiehu@Chickiehu-DESK:~/DEV/lock$ ./test1
1436662
chickiehu@Chickiehu-DESK:~/DEV/lock$ ./test1
1504129
```
事实上，不仅不是10000000，甚至还每次都不一样😅。Why？我们知道，在修改一个变量时，CPU首先需要将它从内存加载到自己的Cache，进行计算后再存回内存。可是这里多个线程同时处理同一个变量，于是可能出现上一个线程从Cache中取了值用于计算，还没有把新的值放回Cache，下一个线程就开始从Cache中读取了。

![](lost-update.svg)
如图所示，`count_`并没有按照我们的预期更新。为了解决这个问题，一种非常简单的想法就是让每个线程的操作结束之后，再允许下一个线程开始它的操作。**锁**就是为此而生的。

## 怎么锁上
### `std::mutex`
这是C++11中正式引入的基本的互斥锁，它通过调用对应平台提供的多线程API（例如Linux的`futex`和Win32的`CreateMutex`），提供一个统一的实现。

`mutex`是mutual exclusion（互斥）的缩写，它的功能也正如名字所示，在不同线程之间制造互斥。同一时间同一个mutex只能被一个线程所持有，这通过`lock()`和`unlock()`实现。让我们对test1的代码进行改造，来看看如何使用。

```cpp
#include <bits/stdc++.h>
using namespace std;

mutex mtx; // define a mutex
class Counter {
	public:
	Counter() : count_(0) {}
	void increment() {
		mtx.lock(); // we add this
		count_++;
		mtx.unlock(); // and this
	}
	long value() const { return count_; }

	private:
	long count_;
};

constexpr int kThreads = 10;
constexpr int kItersPerThread = 1000000;

int main() {
	Counter counter;
	vector<thread> threads;
	for (int i = 0; i < kThreads; ++i)
		threads.emplace_back([&] {
			for (int j = 0; j < kItersPerThread; ++j)
				counter.increment();
		});
	for (auto &t : threads)
		t.join();
	cout << counter.value() << "\n";
	return 0;
}
```
注意到我们在`increment()`中添加了两行好东西。在执行自增前，`increment()`首先调用了`mtx.lock();`，**持有了这个锁**。在`lock()`之后，如果我们还想要再一次调用`lock()`是不可行的，这时线程会进入阻塞状态，直到持有锁的代码调用了`mtx.unlock()`释放了互斥锁。

![](mutex.svg)
这样一来，我们就能够确保每次只有一个线程在操作`count_`，它的值也就能够正常更新了。

```bash
chickiehu@Chickiehu-DESK:~/DEV/lock$ ./test2
10000000
chickiehu@Chickiehu-DESK:~/DEV/lock$ ./test2
10000000
chickiehu@Chickiehu-DESK:~/DEV/lock$ ./test2
10000000
```

### `std::atomic<T>`

不难注意到，我们上面的操作是让`count_`自增的三步操作——从Cache中读取、+1、存回Cache——打包成一个不可拆分的整体，和原子有点像（虽然原子可以再拆分但是这些并不重要）

那么，可不可以让`count_`自己的操作就变成原子化的，而不是我们手动添加互斥锁呢？当然可以，C++11中同时引入了`std::atomic<T>`，它将指定类型进行**原子化包装**，也就是提供了一系列原子化的操作。

最基本的操作包括
| 操作 | 作用 |
| --- | --- |
| `load()` / `store(v)` | 原子读 / 原子写 |
| `exchange(v)` | 原子写入新值并返回旧值 |
| `fetch_add(d)` / `fetch_sub(d)` | 原子读-改-写（RMW），返回**旧值**（`++`/`--` 返回新值） |

当然`atomic`远比其看上去的复杂很多，不过别的暂时先按下不表。

让我们看看如何改造
```cpp
#include <bits/stdc++.h>
using namespace std;


class Counter {
	public:
	Counter() : count_(0) {}
	void increment() {
        count_.fetch_add(1); // atomic operation
	}
	long value() const { return count_.load(); }

	private:
	atomic<long> count_;
};

constexpr int kThreads = 10;
constexpr int kItersPerThread = 1000000;

int main() {
	Counter counter;
	vector<thread> threads;
	for (int i = 0; i < kThreads; ++i)
		threads.emplace_back([&] {
			for (int j = 0; j < kItersPerThread; ++j)
				counter.increment();
		});
	for (auto &t : threads)
		t.join();
	cout << counter.value() << "\n";
	return 0;
}
```
不出意外，这份代码的结果也是10000000