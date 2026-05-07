import Cocoa
import Carbon.HIToolbox

// MARK: - Data Model

struct TaskItem: Codable {
    var title: String
    var short: String
    var completed: Bool
    var working: Bool
}

struct TaskData: Codable {
    var today: [TaskItem]
    var weekly: [TaskItem]
    var others: [TaskItem]
    var lastUpdated: String
}

// MARK: - Flipped View (top-down coordinate system)

class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Hover Row View

class HoverRowView: FlippedView {
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow],
            owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
    }

    override func mouseExited(with event: NSEvent) {
        layer?.backgroundColor = nil
    }
}

// MARK: - Task View Controller

class TaskViewController: NSViewController {

    var taskData = TaskData(today: [], weekly: [], others: [], lastUpdated: "")
    var selectedTab = 0

    var onToggleWorking: ((String, Int) -> Void)?
    var onMarkComplete: ((String, Int) -> Void)?
    var onAddTask: ((String) -> Void)?
    var onRefresh: (() -> Void)?
    var onQuit: (() -> Void)?

    private let segmented = NSSegmentedControl()
    private let addTaskField = NSTextField()
    private let addTaskBtn = NSButton(title: "+", target: nil, action: nil)
    private let scrollView = NSScrollView()
    private let docView = FlippedView()
    private let footerLabel = NSTextField(labelWithString: "")
    private var refreshBtn = NSButton(title: "Refresh", target: nil, action: nil)
    private var quitBtn = NSButton(title: "Quit", target: nil, action: nil)

    private let popoverWidth: CGFloat = 340
    private let rowHeight: CGFloat = 30
    private let completedRowHeight: CGFloat = 26
    private let maxScrollHeight: CGFloat = 340

    override func loadView() {
        let wrapper = FlippedView(frame: NSRect(x: 0, y: 0, width: popoverWidth, height: 200))
        self.view = wrapper

        // Segmented control (horizontal tabs) — segments rebuilt in reloadContent
        segmented.segmentStyle = .automatic
        segmented.target = self
        segmented.action = #selector(tabChanged)
        segmented.frame = NSRect(x: 12, y: 10, width: popoverWidth - 24, height: 24)
        wrapper.addSubview(segmented)

        // Add task input
        addTaskField.placeholderString = "Add a task to Today…"
        addTaskField.font = .systemFont(ofSize: 12)
        addTaskField.bezelStyle = .roundedBezel
        addTaskField.frame = NSRect(x: 12, y: 40, width: popoverWidth - 52, height: 24)
        addTaskField.target = self
        addTaskField.action = #selector(addTaskSubmit)
        wrapper.addSubview(addTaskField)

        addTaskBtn.target = self
        addTaskBtn.action = #selector(addTaskSubmit)
        addTaskBtn.bezelStyle = .recessed
        addTaskBtn.font = .boldSystemFont(ofSize: 14)
        addTaskBtn.frame = NSRect(x: popoverWidth - 36, y: 40, width: 26, height: 24)
        wrapper.addSubview(addTaskBtn)

        // Scroll view
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.documentView = docView
        wrapper.addSubview(scrollView)

        // Footer
        footerLabel.isEditable = false
        footerLabel.isBezeled = false
        footerLabel.drawsBackground = false
        footerLabel.font = .systemFont(ofSize: 10)
        footerLabel.textColor = .tertiaryLabelColor
        wrapper.addSubview(footerLabel)

        refreshBtn.target = self
        refreshBtn.action = #selector(refreshTapped)
        refreshBtn.bezelStyle = .recessed
        refreshBtn.controlSize = .small
        refreshBtn.font = .systemFont(ofSize: 11)
        wrapper.addSubview(refreshBtn)

        quitBtn.target = self
        quitBtn.action = #selector(quitTapped)
        quitBtn.bezelStyle = .recessed
        quitBtn.controlSize = .small
        quitBtn.font = .systemFont(ofSize: 11)
        wrapper.addSubview(quitBtn)

        reloadContent()
    }

    @objc func tabChanged() {
        selectedTab = segmented.selectedSegment
        reloadContent()
    }

    func selectTab(key: String) {
        let tabs = visibleTabs()
        if let idx = tabs.firstIndex(of: key) {
            selectedTab = idx
            segmented.selectedSegment = idx
        }
    }

    func update(taskData: TaskData) {
        self.taskData = taskData
        rebuildSegments()
        autoSelectTab()
        reloadContent()
    }

    private func inProgressRefs() -> [(category: String, index: Int, task: TaskItem)] {
        var refs: [(String, Int, TaskItem)] = []
        for (i, t) in taskData.today.enumerated() where t.working && !t.completed {
            refs.append(("today", i, t))
        }
        for (i, t) in taskData.weekly.enumerated() where t.working && !t.completed {
            refs.append(("weekly", i, t))
        }
        for (i, t) in taskData.others.enumerated() where t.working && !t.completed {
            refs.append(("others", i, t))
        }
        return refs
    }

    private func visibleTabs() -> [String] {
        var tabs: [String] = []
        if !inProgressRefs().isEmpty { tabs.append("inprogress") }
        tabs.append(contentsOf: ["today", "weekly", "others"])
        return tabs
    }

    private func rebuildSegments() {
        let tabs = visibleTabs()
        segmented.segmentCount = tabs.count
        for (i, key) in tabs.enumerated() {
            let label: String
            switch key {
            case "inprogress": label = "In Progress"
            case "today": label = "Today"
            case "weekly": label = "Weekly"
            case "others": label = "Others"
            default: label = key
            }
            segmented.setLabel(label, forSegment: i)
        }
        if selectedTab >= tabs.count { selectedTab = 0 }
        segmented.selectedSegment = selectedTab
    }

    private func autoSelectTab() {
        let tabs = visibleTabs()
        func hasActive(_ key: String) -> Bool {
            switch key {
            case "inprogress": return !inProgressRefs().isEmpty
            case "today": return taskData.today.contains(where: { !$0.completed })
            case "weekly": return taskData.weekly.contains(where: { !$0.completed })
            case "others": return taskData.others.contains(where: { !$0.completed })
            default: return false
            }
        }
        if selectedTab < tabs.count && hasActive(tabs[selectedTab]) { return }
        for i in 0..<tabs.count {
            if hasActive(tabs[i]) {
                selectedTab = i
                segmented.selectedSegment = i
                return
            }
        }
    }

    func reloadContent() {
        guard isViewLoaded else { return }
        docView.subviews.forEach { $0.removeFromSuperview() }

        let tabs = visibleTabs()
        let currentKey = (selectedTab < tabs.count) ? tabs[selectedTab] : "today"

        var y: CGFloat = 4

        if currentKey == "inprogress" {
            let refs = inProgressRefs()
            if refs.isEmpty {
                let label = NSTextField(labelWithString: "No tasks in progress")
                label.font = .systemFont(ofSize: 13)
                label.textColor = .secondaryLabelColor
                label.frame = NSRect(x: 16, y: y + 6, width: popoverWidth - 32, height: 18)
                docView.addSubview(label)
                y += 30
            }
            for ref in refs {
                let row = makeActiveRow(task: ref.task, category: ref.category, index: ref.index, y: y)
                docView.addSubview(row)
                y += rowHeight
            }
            y += 4
            docView.frame = NSRect(x: 0, y: 0, width: popoverWidth, height: y)
            layoutFrame(contentHeight: y)
            return
        }

        let (tasks, category) = currentTabData()
        let active = tasks.enumerated().filter { !$0.element.completed }
        let completed = tasks.enumerated().filter { $0.element.completed }

        if active.isEmpty && completed.isEmpty {
            let label = NSTextField(labelWithString: "No tasks")
            label.font = .systemFont(ofSize: 13)
            label.textColor = .secondaryLabelColor
            label.frame = NSRect(x: 16, y: y + 6, width: popoverWidth - 32, height: 18)
            docView.addSubview(label)
            y += 30
        }

        for (index, task) in active {
            let row = makeActiveRow(task: task, category: category, index: index, y: y)
            docView.addSubview(row)
            y += rowHeight
        }

        if !completed.isEmpty && !active.isEmpty {
            let sep = NSBox(frame: NSRect(x: 12, y: y + 2, width: popoverWidth - 24, height: 1))
            sep.boxType = .separator
            docView.addSubview(sep)
            y += 6
        }

        if !completed.isEmpty {
            let header = NSTextField(labelWithString: "Completed")
            header.font = .systemFont(ofSize: 10, weight: .medium)
            header.textColor = .tertiaryLabelColor
            header.isBezeled = false
            header.drawsBackground = false
            header.isEditable = false
            header.frame = NSRect(x: 16, y: y, width: 100, height: 14)
            docView.addSubview(header)
            y += 16
        }

        for (_, task) in completed {
            let row = makeCompletedRow(task: task, y: y)
            docView.addSubview(row)
            y += completedRowHeight
        }

        y += 4
        docView.frame = NSRect(x: 0, y: 0, width: popoverWidth, height: y)
        layoutFrame(contentHeight: y)
    }

    private func layoutFrame(contentHeight: CGFloat) {
        let tabAreaHeight: CGFloat = 70  // tabs + add-task input
        let scrollHeight = min(contentHeight, maxScrollHeight)
        let footerHeight: CGFloat = 28

        scrollView.frame = NSRect(x: 0, y: tabAreaHeight, width: popoverWidth, height: scrollHeight)

        let footerY = tabAreaHeight + scrollHeight + 4
        footerLabel.stringValue = "Updated: \(taskData.lastUpdated)"
        footerLabel.sizeToFit()
        footerLabel.frame = NSRect(x: 12, y: footerY + 2, width: 180, height: 14)

        quitBtn.sizeToFit()
        let qw = quitBtn.frame.width
        quitBtn.frame = NSRect(x: popoverWidth - qw - 10, y: footerY, width: qw, height: 20)

        refreshBtn.sizeToFit()
        let rw = refreshBtn.frame.width
        refreshBtn.frame = NSRect(x: popoverWidth - qw - rw - 16, y: footerY, width: rw, height: 20)

        let totalHeight = tabAreaHeight + scrollHeight + footerHeight
        self.preferredContentSize = NSSize(width: popoverWidth, height: totalHeight)
    }

    private func makeActiveRow(task: TaskItem, category: String, index: Int, y: CGFloat) -> NSView {
        let row = HoverRowView(frame: NSRect(x: 4, y: y, width: popoverWidth - 8, height: rowHeight))
        row.wantsLayer = true
        row.layer?.cornerRadius = 4

        let tag = encodeTag(category: category, index: index)

        let status = NSTextField(labelWithString: task.working ? "🟢" : "○")
        status.font = .systemFont(ofSize: 12)
        status.frame = NSRect(x: 10, y: 5, width: 20, height: 20)
        row.addSubview(status)

        let titleLabel = NSTextField(labelWithString: task.title)
        titleLabel.font = .systemFont(ofSize: 13)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.isBezeled = false
        titleLabel.drawsBackground = false
        titleLabel.isEditable = false
        titleLabel.isSelectable = false
        let titleWidth = popoverWidth - 8 - 32 - 60
        titleLabel.frame = NSRect(x: 32, y: 5, width: titleWidth, height: 20)
        row.addSubview(titleLabel)

        let rowWidth = popoverWidth - 8
        let toggleBtn = NSButton(frame: NSRect(x: rowWidth - 54, y: 3, width: 24, height: 24))
        if let img = NSImage(systemSymbolName: task.working ? "stop.fill" : "play.fill",
                             accessibilityDescription: task.working ? "Stop" : "Start") {
            toggleBtn.image = img
            toggleBtn.contentTintColor = task.working ? .systemOrange : .systemGreen
        }
        toggleBtn.isBordered = false
        toggleBtn.target = self
        toggleBtn.action = #selector(toggleWorkingTapped(_:))
        toggleBtn.tag = tag
        row.addSubview(toggleBtn)

        let completeBtn = NSButton(frame: NSRect(x: rowWidth - 28, y: 3, width: 24, height: 24))
        if let img = NSImage(systemSymbolName: "checkmark.circle",
                             accessibilityDescription: "Complete") {
            completeBtn.image = img
            completeBtn.contentTintColor = .systemBlue
        }
        completeBtn.isBordered = false
        completeBtn.target = self
        completeBtn.action = #selector(markCompleteTapped(_:))
        completeBtn.tag = tag
        row.addSubview(completeBtn)

        return row
    }

    private func makeCompletedRow(task: TaskItem, y: CGFloat) -> NSView {
        let row = NSView(frame: NSRect(x: 4, y: y, width: popoverWidth - 8, height: completedRowHeight))

        let title = "✓ \(task.title)"
        let label = NSTextField(labelWithString: "")
        label.attributedStringValue = NSAttributedString(string: title, attributes: [
            .strikethroughStyle: NSUnderlineStyle.single.rawValue,
            .foregroundColor: NSColor.tertiaryLabelColor,
            .font: NSFont.systemFont(ofSize: 12)
        ])
        label.lineBreakMode = .byTruncatingTail
        label.isBezeled = false
        label.drawsBackground = false
        label.isEditable = false
        label.isSelectable = false
        label.frame = NSRect(x: 14, y: 3, width: popoverWidth - 40, height: 18)
        row.addSubview(label)

        return row
    }

    private func currentTabData() -> ([TaskItem], String) {
        let tabs = visibleTabs()
        let key = (selectedTab < tabs.count) ? tabs[selectedTab] : "today"
        switch key {
        case "weekly": return (taskData.weekly, "weekly")
        case "others": return (taskData.others, "others")
        default: return (taskData.today, "today")
        }
    }

    private func encodeTag(category: String, index: Int) -> Int {
        switch category {
        case "weekly": return 1000 + index
        case "others": return 2000 + index
        default: return index
        }
    }

    private func decodeTag(_ tag: Int) -> (String, Int) {
        if tag >= 2000 { return ("others", tag - 2000) }
        if tag >= 1000 { return ("weekly", tag - 1000) }
        return ("today", tag)
    }

    @objc func toggleWorkingTapped(_ sender: NSButton) {
        let (category, index) = decodeTag(sender.tag)
        onToggleWorking?(category, index)
    }

    @objc func markCompleteTapped(_ sender: NSButton) {
        let (category, index) = decodeTag(sender.tag)
        onMarkComplete?(category, index)
    }

    @objc func addTaskSubmit() {
        let text = addTaskField.stringValue.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        addTaskField.stringValue = ""
        onAddTask?(text)
    }

    @objc func refreshTapped() { onRefresh?() }
    @objc func quitTapped() { onQuit?() }
}

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var popover: NSPopover!
    var taskVC: TaskViewController!
    var refreshTimer: Timer?
    var taskData: TaskData = TaskData(today: [], weekly: [], others: [], lastUpdated: "")

    let tasksFilePath: String = {
        return NSString(string: "~/.claude/taskbar/tasks.json").expandingTildeInPath
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.action = #selector(statusItemClicked)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        loadTasks()
        updateTitle()

        taskVC = TaskViewController()
        taskVC.taskData = taskData
        taskVC.onToggleWorking = { [weak self] cat, idx in self?.toggleWorking(category: cat, index: idx) }
        taskVC.onMarkComplete = { [weak self] cat, idx in self?.markComplete(category: cat, index: idx) }
        taskVC.onAddTask = { [weak self] title in self?.addTask(title: title) }
        taskVC.onRefresh = { [weak self] in self?.refreshNow() }
        taskVC.onQuit = { NSApplication.shared.terminate(nil) }

        popover = NSPopover()
        popover.contentViewController = taskVC
        popover.behavior = .transient
        popover.animates = true

        refreshTimer = Timer.scheduledTimer(timeInterval: 30.0, target: self,
                                            selector: #selector(timerFired), userInfo: nil, repeats: true)
        registerHotkey()
    }

    // MARK: - Popover

    private var lastPopoverToggle: TimeInterval = 0

    @objc func statusItemClicked() {
        togglePopover()
    }

    @objc func togglePopover() {
        // Debounce: ignore rapid-fire triggers within 0.4s
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastPopoverToggle > 0.4 else { return }
        lastPopoverToggle = now

        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    func showPopover() {
        loadTasks()
        updateTitle()
        taskVC.update(taskData: taskData)
        guard let button = statusItem.button else { return }

        // Temporarily suppress transient auto-close so the hotkey
        // keypress event doesn't immediately dismiss the popover
        popover.behavior = .applicationDefined
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)

        // Re-enable click-outside-to-close after the key event has drained
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.popover.behavior = .transient
        }
    }

    // MARK: - Global Hotkey (Cmd+Shift+T)

    func registerHotkey() {
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x5442), id: 1) // "TB"
        let modifiers: UInt32 = UInt32(cmdKey | shiftKey)
        let keyCode: UInt32 = 17 // 'T' key

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))

        let handler: EventHandlerUPP = { _, event, _ -> OSStatus in
            guard let delegate = NSApplication.shared.delegate as? AppDelegate else {
                return noErr
            }
            DispatchQueue.main.async { delegate.togglePopover() }
            return noErr
        }

        InstallEventHandler(GetApplicationEventTarget(), handler, 1, &eventType, nil, nil)
        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    @objc func timerFired() {
        loadTasks()
        updateTitle()
        if popover.isShown {
            taskVC.update(taskData: taskData)
        }
    }

    // MARK: - Load / Save

    func loadTasks() {
        let url = URL(fileURLWithPath: tasksFilePath)
        guard let data = try? Data(contentsOf: url) else { return }
        guard let decoded = try? JSONDecoder().decode(TaskData.self, from: data) else { return }
        taskData = decoded
    }

    func saveTasks() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        guard let data = try? encoder.encode(taskData) else { return }
        let url = URL(fileURLWithPath: tasksFilePath)
        try? data.write(to: url, options: .atomic)
    }

    // MARK: - Status Bar Title

    func updateTitle() {
        let allTasks = taskData.today + taskData.weekly + taskData.others
        let workingTasks = allTasks.filter { $0.working }
        if workingTasks.isEmpty {
            statusItem.button?.title = "📋"
        } else {
            // Show only first working task, truncated tight
            let name = workingTasks[0].short
            let truncated = name.count > 12 ? String(name.prefix(11)) + "…" : name
            let suffix = workingTasks.count > 1 ? " +\(workingTasks.count - 1)" : ""
            statusItem.button?.title = "🔨 \(truncated)\(suffix)"
        }
    }

    // MARK: - Actions

    func addTask(title: String) {
        let short = title.count > 20 ? String(title.prefix(19)) + "…" : title
        let newTask = TaskItem(title: title, short: short, completed: false, working: false)
        taskData.today.insert(newTask, at: 0)
        saveTasks()
        taskVC.selectTab(key: "today")
        taskVC.update(taskData: taskData)

        // Send to Slack
        let scriptPath = NSString(string: "~/.claude/taskbar/add-task.sh").expandingTildeInPath
        runScript(path: scriptPath, arguments: [title])
    }

    func toggleWorking(category: String, index: Int) {
        switch category {
        case "today":
            guard index < taskData.today.count else { return }
            taskData.today[index].working.toggle()
        case "weekly":
            guard index < taskData.weekly.count else { return }
            taskData.weekly[index].working.toggle()
        case "others":
            guard index < taskData.others.count else { return }
            taskData.others[index].working.toggle()
        default: return
        }
        saveTasks()
        updateTitle()
        taskVC.update(taskData: taskData)
    }

    func markComplete(category: String, index: Int) {
        var title = ""
        switch category {
        case "today":
            guard index < taskData.today.count else { return }
            taskData.today[index].completed = true
            taskData.today[index].working = false
            title = taskData.today[index].title
        case "weekly":
            guard index < taskData.weekly.count else { return }
            taskData.weekly[index].completed = true
            taskData.weekly[index].working = false
            title = taskData.weekly[index].title
        case "others":
            guard index < taskData.others.count else { return }
            taskData.others[index].completed = true
            taskData.others[index].working = false
            title = taskData.others[index].title
        default: return
        }
        saveTasks()
        updateTitle()
        taskVC.update(taskData: taskData)

        let scriptPath = NSString(string: "~/.claude/taskbar/complete.sh").expandingTildeInPath
        runScript(path: scriptPath, arguments: [title])
        sendNotification(title: "Task Complete", body: title)
    }

    @objc func refreshNow() {
        let scriptPath = NSString(string: "~/.claude/taskbar/refresh.sh").expandingTildeInPath
        runScript(path: scriptPath, arguments: [])

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self = self else { return }
            self.loadTasks()
            self.updateTitle()
            self.taskVC.update(taskData: self.taskData)
        }
    }

    func sendNotification(title: String, body: String) {
        let escapedTitle = title.replacingOccurrences(of: "\"", with: "\\\"")
        let escapedBody = body.replacingOccurrences(of: "\"", with: "\\\"")
        let script = "display notification \"\(escapedBody)\" with title \"\(escapedTitle)\" sound name \"Glass\""
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        DispatchQueue.global(qos: .utility).async {
            try? process.run()
            process.waitUntilExit()
        }
    }

    func runScript(path: String, arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [path] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        DispatchQueue.global(qos: .utility).async {
            try? process.run()
            process.waitUntilExit()
        }
    }
}

// MARK: - Main

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
