import SwiftUI
import SahiCore

struct MenuView: View {
    @EnvironmentObject private var power: PowerController
    @EnvironmentObject private var updates: Updates

    @State private var contentHeight: CGFloat = 0
    @State private var backupPassword = ""

    /// Everything on one screen. If the screen is too short for it, it scrolls instead of clipping.
    /// The height is measured, not left to ViewThatFits: the menu bar window offers almost no
    /// height at first, and a view that picks the scrolling fallback there stays a thin strip.
    var body: some View {
        let limit = (NSScreen.main?.visibleFrame.height ?? 900) - 24
        let measured = content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        return Group {
            if contentHeight > limit {
                ScrollView { measured }.frame(height: limit)
            } else {
                measured
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(Brand.accentText)
        .animation(Motion.smooth, value: power.lidClosed)
        .animation(Motion.smooth, value: power.lidHoldFailed)
        .animation(Motion.smooth, value: power.networkDown)
        .onAppear { power.refreshSavedNetworks() }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if power.networkDown { networkBanner }

            VStack(alignment: .leading, spacing: 7) {
                sectionTitle(timerTitle)
                HStack(spacing: 6) {
                    chip(tr("ما يطفي", "No limit"), selected: power.autoOffMinutes == 0) { power.autoOffMinutes = 0 }
                    chip(tr("ساعة", "1h"), selected: power.autoOffMinutes == 60) { power.autoOffMinutes = 60 }
                    chip(tr("ساعتين", "2h"), selected: power.autoOffMinutes == 120) { power.autoOffMinutes = 120 }
                    chip(tr("٤ ساعات", "4h"), selected: power.autoOffMinutes == 240) { power.autoOffMinutes = 240 }
                    chip(tr("٨ ساعات", "8h"), selected: power.autoOffMinutes == 480) { power.autoOffMinutes = 480 }
                }
            }

            group {
                toggleRow("laptopcomputer", tr("يكمّل والغطا مقفّل", "Stay awake with lid closed"), isOn: $power.lidClosed)
                if power.lidClosed, power.lidHoldFailed {
                    Divider()
                    noteRow(tr("هذا الإصدار من النظام ما يدعم وضع الغطا المقفّل",
                               "This macOS version doesn't support staying awake with the lid closed"))
                }
                Divider()
                toggleRow("lock", tr("اقفل الشاشة", "Lock the screen"), isOn: $power.lockOnLid)
            }

            group {
                VStack(alignment: .leading, spacing: 8) {
                    rowLabel("battery.25", tr("يوقف إذا الشحن أقل من", "Pause when battery is below"))
                    HStack(spacing: 6) {
                        chip(tr("أبد", "Never"), selected: power.minBattery == 0) { power.minBattery = 0 }
                        ForEach([10, 20, 30, 50], id: \.self) { value in
                            chip(tr("\(num(value))٪", "\(value)%"), selected: power.minBattery == value) {
                                power.minBattery = value
                            }
                        }
                    }
                }
                .padding(.vertical, 8)
                Divider()
                toggleRow("thermometer.medium", tr("يوقف إذا حمي الجهاز", "Pause when your Mac is hot"), isOn: $power.stopWhenHot)
                Divider()
                toggleRow("powerplug", tr("يشتغل على الشاحن بس", "Run only when plugged in"), isOn: $power.chargingOnly)
            }

            group {
                toggleRow("arrow.up.forward.app", tr("يفتح مع تشغيل الجهاز", "Open at login"), isOn: $power.launchAtLogin)
                Divider()
                toggleRow("bell", tr("نبّهني إذا انقطع النت", "Notify when the internet drops"), isOn: $power.notify)
                Divider()
                HStack(spacing: 10) {
                    rowLabel("wifi", tr("شبكة احتياطية", "Backup network"))
                        .layoutPriority(1)
                    Spacer(minLength: 6)
                    Menu {
                        Button(tr("بدون", "None")) { power.backupNetwork = "" }
                        Divider()
                        ForEach(power.savedNetworks, id: \.self) { name in
                            Button(name) { power.backupNetwork = name }
                        }
                    } label: {
                        Text(power.backupNetwork.isEmpty ? tr("بدون", "None") : shortName(power.backupNetwork))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel(tr("شبكة احتياطية", "Backup network"))
                }
                .padding(.vertical, 6)
                if !power.backupNetwork.isEmpty { backupSetup }
                Divider()
                HStack(spacing: 10) {
                    rowLabel("globe", tr("اللغة", "Language"))
                    Spacer(minLength: 6)
                    SahiSegments(items: [
                        .init(id: "system", title: tr("تلقائي", "Auto")) { power.language = "system" },
                        .init(id: "en", title: "EN") { power.language = "en" },
                        .init(id: "ar", title: "ع") { power.language = "ar" },
                    ], selected: power.language)
                    .frame(width: 150)
                }
                .padding(.vertical, 6)
                if updates.isAvailable {
                    Divider()
                    HStack(spacing: 10) {
                        rowLabel("arrow.down.circle", tr("الإصدار \(digits(updates.version))", "Version \(updates.version)"))
                        Spacer(minLength: 6)
                        Button(tr("فيه تحديث؟", "Check for updates")) { updates.check() }
                            .buttonStyle(SahiButton(compact: true))
                            .disabled(!updates.canCheck)
                    }
                    .padding(.vertical, 6)
                }
            }

            Button {
                NSApp.terminate(nil)
            } label: {
                Label(tr("إغلاق صاحي", "Quit Sahi"), systemImage: "power")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SahiButton())
            .keyboardShortcut("q")
        }
        .font(.system(size: 14))
        .padding(16)
        .frame(width: 350)
    }

    /// macOS does not share its saved Wi-Fi passwords, so the user gives it once and tests it here.
    private var backupSetup: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !power.locationAllowed {
                HStack(spacing: 8) {
                    Text(tr("اسمح لصاحي بخدمات الموقع عشان يشوف أسماء الشبكات. ما يقرأ موقعك.",
                            "Allow Location for Sahi so it can see Wi-Fi names. It never reads your location."))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button(tr("اسمح", "Allow")) { power.allowLocation() }
                        .buttonStyle(SahiButton(compact: true))
                }
            }
            HStack(spacing: 8) {
                SecureField(
                    power.hasBackupPassword ? tr("كلمة السر محفوظة", "Password saved") : tr("كلمة السر (إذا احتاج)", "Password (only if needed)"),
                    text: $backupPassword
                )
                .textFieldStyle(.roundedBorder)
                .onSubmit(runBackupTest)
                Button(tr("جرّب", "Test"), action: runBackupTest)
                    .buttonStyle(SahiButton(compact: true))
                    .disabled(power.backupTest == .testing)
            }
            if let note = backupTestNote {
                Text(note.text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(note.ok ? Brand.accentText : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 8)
        .onChange(of: power.backupNetwork) { backupPassword = "" }
    }

    /// An empty field re-tests with the password that is already saved.
    private func runBackupTest() {
        let saved = BackupPassword.read(for: power.backupNetwork) ?? ""
        power.testBackup(password: backupPassword.isEmpty ? saved : backupPassword)
        backupPassword = ""
    }

    private var backupTestNote: (text: String, ok: Bool)? {
        switch power.backupTest {
        case nil:
            return nil
        case .testing:
            return (tr("يجرّب الاتصال…", "Trying to join…"), true)
        case .finished(.joined):
            return (tr("تمام، جهازك الحين على \(power.backupNetwork).", "It works. Your Mac is now on \(power.backupNetwork)."), true)
        case .finished(.notFound):
            return (tr("ما لقيت الشبكة. شغّل نقطة الاتصال وخلّها قريبة.", "Network not found. Turn the hotspot on and keep it close."), false)
        case .finished(.needsLocation):
            return (tr("صاحي ما يشوف أسماء الشبكات. اسمح له بخدمات الموقع.", "Sahi can't see Wi-Fi names. Allow Location first."), false)
        case .finished(.refused):
            return (tr("ما قدر يتصل. اكتب كلمة السر وجرّب مرة ثانية.", "Couldn't join. Enter the password and try again."), false)
        }
    }

    /// Long network names would push the row label onto two lines.
    private func shortName(_ name: String) -> String {
        name.count > 18 ? String(name.prefix(17)) + "…" : name
    }

    private var networkBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
            Text(tr("النت مقطوع", "No internet connection"))
            Spacer(minLength: 0)
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.orange)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(statusColor.opacity(0.18))
                Image(systemName: statusIcon)
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(statusColor)
                    .id(statusIcon)
                    .transition(.opacity.combined(with: .scale(scale: 0.7)))
            }
            .frame(width: 46, height: 46)
            .scaleEffect(power.outcome.keepAwake ? 1 : 0.94)

            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.opacity)
                    .id(statusTitle)
                    .transition(.opacity)
                Text(statusDetail)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .id(statusDetail)
                    .transition(.opacity)
            }
            Spacer(minLength: 4)
            Toggle("", isOn: $power.enabled)
                .toggleStyle(SahiSwitch(size: .large))
                .labelsHidden()
                .accessibilityLabel(tr("خلّ جهازك صاحي", "Keep your Mac awake"))
        }
        .animation(Motion.spring, value: power.outcome)
        .animation(Motion.smooth, value: power.enabled)
    }

    // MARK: Building blocks

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(.secondary)
    }

    /// A rounded list: rows inside, hairlines between them.
    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }

    private func rowLabel(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Brand.accentText)
                .frame(width: 24, height: 24)
                .background(Brand.accentText.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
            Text(title).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func toggleRow(_ icon: String, _ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            rowLabel(icon, title)
            Spacer(minLength: 6)
            Toggle("", isOn: isOn)
                .toggleStyle(SahiSwitch(size: .small))
                .labelsHidden()
                .accessibilityLabel(title)
        }
        .padding(.vertical, 6)
    }

    private func noteRow(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 9)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Motion.smooth) { action() }
        } label: {
            Text(title)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .foregroundStyle(selected ? Brand.ink : Color.primary)
                .background(selected ? Brand.lime : Color.secondary.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Status copy

    private var statusIcon: String {
        if power.outcome.blocked != nil { return "exclamationmark.triangle.fill" }
        return power.outcome.keepAwake ? "apple.terminal.fill" : "moon.zzz.fill"
    }

    private var statusColor: Color {
        if power.outcome.blocked != nil { return .yellow }
        return power.outcome.keepAwake ? Brand.accentText : .secondary
    }

    private var statusTitle: String {
        if let blocked = power.outcome.blocked {
            switch blocked {
            case .battery: return tr("وقف: الشحن قليل", "Paused: low battery")
            case .heat: return tr("وقف: الجهاز حامي", "Paused: Mac is hot")
            case .unplugged: return tr("وقف: الشاحن مفصول", "Paused: not plugged in")
            }
        }
        if power.outcome.keepAwake { return tr("جهازك صاحي", "Your Mac is awake") }
        return tr("جهازك ينام عادي", "Your Mac can sleep")
    }

    /// One short line. Details live in the rows below, not here.
    private var statusDetail: String {
        if power.outcome.blocked != nil { return tr("يكمّل لما يرجع الوضع طبيعي", "Resumes when it's safe") }
        guard power.outcome.keepAwake else {
            return tr("شغّله عشان ما ينام", "Turn on to stay awake")
        }
        return power.lidHoldActive
            ? tr("تقدر تقفّل الغطا", "You can close the lid")
            : tr("ينام إذا قفّلت الغطا", "Sleeps when the lid closes")
    }

    private var timerTitle: String {
        guard let offAt = power.offAt else { return tr("يطفي بعد", "Turn off after") }
        return tr("يطفي الساعة ", "Turns off at ") + offAt.formatted(date: .omitted, time: .shortened)
    }
}

/// Soft rounded button.
struct SahiButton: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(Color.primary)
            .padding(.horizontal, compact ? 12 : 10)
            .padding(.vertical, compact ? 5 : 8)
            .background(Color.secondary.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}
