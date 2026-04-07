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

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var refreshTimer: Timer?
    var taskData: TaskData = TaskData(today: [], weekly: [], others: [], lastUpdated: "")

    let tasksFilePath: String = {
        return NSString(string: "~/.claude/taskbar/tasks.json").expandingTildeInPath
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        loadTasks()
        buildMenu()

        refreshTimer = Timer.scheduledTimer(timeInterval: 30.0, target: self,
                                            selector: #selector(timerFired), userInfo: nil, repeats: true)

        registerHotkey()
    }

    // MARK: - Global Hotkey (Cmd+Shift+T)

    func registerHotkey() {
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x5442), id: 1) // "TB"
        let modifiers: UInt32 = UInt32(cmdKey | shiftKey)
        let keyCode: UInt32 = 17 // 'T' key

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))

        let handler: EventHandlerUPP = { _, event, _ -> OSStatus in
            guard let item = (NSApplication.shared.delegate as? AppDelegate)?.statusItem else {
                return noErr
            }
            item.button?.performClick(nil)
            return noErr
        }

        InstallEventHandler(GetApplicationEventTarget(), handler, 1, &eventType, nil, nil)
        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    @objc func timerFired() {
        loadTasks()
        buildMenu()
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

    // MARK: - Menu Title

    func updateTitle() {
        let allTasks = taskData.today + taskData.weekly + taskData.others
        let workingTasks = allTasks.filter { $0.working }
        if workingTasks.isEmpty {
            statusItem.button?.title = "📋"
        } else {
            let names = workingTasks.map { $0.short }.joined(separator: " | ")
            statusItem.button?.title = "🔨 \(names)"
        }
    }

    // MARK: - Build Menu

    func buildMenu() {
        updateTitle()

        let menu = NSMenu()

        addSection(menu: menu, header: "📅 TODAY'S TASKS", tasks: taskData.today, category: "today")
        menu.addItem(NSMenuItem.separator())
        addSection(menu: menu, header: "📆 WEEKLY TASKS", tasks: taskData.weekly, category: "weekly")
        menu.addItem(NSMenuItem.separator())
        addSection(menu: menu, header: "📁 OTHERS", tasks: taskData.others, category: "others")
        menu.addItem(NSMenuItem.separator())

        // Footer
        let updatedItem = NSMenuItem(title: "Updated: \(taskData.lastUpdated)", action: nil, keyEquivalent: "")
        updatedItem.isEnabled = false
        menu.addItem(updatedItem)

        let refreshItem = NSMenuItem(title: "🔄 Refresh Now", action: #selector(refreshNow), keyEquivalent: "r")
        refreshItem.keyEquivalentModifierMask = .command
        refreshItem.target = self
        menu.addItem(refreshItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = .command
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    func addSection(menu: NSMenu, header: String, tasks: [TaskItem], category: String) {
        let headerItem = NSMenuItem(title: header, action: nil, keyEquivalent: "")
        headerItem.attributedTitle = NSAttributedString(string: header, attributes: [
            .font: NSFont.boldSystemFont(ofSize: 13)
        ])
        headerItem.isEnabled = false
        menu.addItem(headerItem)

        let activeTasks = tasks.enumerated().filter { !$0.element.completed }
        let completedTasks = tasks.enumerated().filter { $0.element.completed }

        for (index, task) in activeTasks {
            let prefix = task.working ? "  🟢 " : "  ○ "
            let item = NSMenuItem(title: "\(prefix)\(task.title)", action: nil, keyEquivalent: "")
            item.representedObject = "\(category):\(index)" as NSString

            let submenu = NSMenu()

            if task.working {
                let stopItem = NSMenuItem(title: "⏹ Stop Working", action: #selector(toggleWorking(_:)), keyEquivalent: "")
                stopItem.target = self
                stopItem.representedObject = "\(category):\(index)" as NSString
                submenu.addItem(stopItem)
            } else {
                let startItem = NSMenuItem(title: "▶️ Start Working", action: #selector(toggleWorking(_:)), keyEquivalent: "")
                startItem.target = self
                startItem.representedObject = "\(category):\(index)" as NSString
                submenu.addItem(startItem)
            }

            let completeItem = NSMenuItem(title: "✅ Mark Complete", action: #selector(markComplete(_:)), keyEquivalent: "")
            completeItem.target = self
            completeItem.representedObject = "\(category):\(index)" as NSString
            submenu.addItem(completeItem)

            item.submenu = submenu
            menu.addItem(item)
        }

        for (index, task) in completedTasks {
            let title = "  ✓ \(task.title)"
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let attributes: [NSAttributedString.Key: Any] = [
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .foregroundColor: NSColor.secondaryLabelColor,
                .font: NSFont.systemFont(ofSize: 13)
            ]
            item.attributedTitle = NSAttributedString(string: title, attributes: attributes)
            item.isEnabled = false
            item.representedObject = "\(category):\(index)" as NSString
            menu.addItem(item)
        }
    }

    // MARK: - Actions

    func taskIndices(from sender: NSMenuItem) -> (String, Int)? {
        guard let rep = sender.representedObject as? NSString else { return nil }
        let parts = (rep as String).split(separator: ":")
        guard parts.count == 2, let idx = Int(parts[1]) else { return nil }
        return (String(parts[0]), idx)
    }

    @objc func toggleWorking(_ sender: NSMenuItem) {
        guard let (category, index) = taskIndices(from: sender) else { return }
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
        buildMenu()
    }

    @objc func markComplete(_ sender: NSMenuItem) {
        guard let (category, index) = taskIndices(from: sender) else { return }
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
        buildMenu()

        let scriptPath = NSString(string: "~/.claude/taskbar/complete.sh").expandingTildeInPath
        runScript(path: scriptPath, arguments: [title])
    }

    @objc func refreshNow() {
        let scriptPath = NSString(string: "~/.claude/taskbar/refresh.sh").expandingTildeInPath
        runScript(path: scriptPath, arguments: [])

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.loadTasks()
            self?.buildMenu()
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

    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - Main

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
