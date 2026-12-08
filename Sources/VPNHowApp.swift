import SwiftUI

@main
struct VPNHowApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
    }
}

private enum AppPalette {
    static let background = Color(red: 0.035, green: 0.047, blue: 0.075)
    static let panel = Color(red: 0.075, green: 0.09, blue: 0.13)
    static let panel2 = Color(red: 0.10, green: 0.12, blue: 0.17)
    static let accent = Color(red: 0.38, green: 0.83, blue: 0.69)
    static let muted = Color(red: 0.53, green: 0.59, blue: 0.68)
}

private enum MainTab: String, CaseIterable {
    case home = "Главная"
    case profiles = "Профили"
    case settings = "Настройки"

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .profiles: return "square.stack.3d.up.fill"
        case .settings: return "slider.horizontal.3"
        }
    }
}

struct ContentView: View {
    @StateObject private var subscriptionStore = SubscriptionStore()
    @State private var selectedTab: MainTab = .home
    @State private var isConnected = false
    @State private var isConnecting = false
    @State private var selectedServer = "Не выбран"
    @State private var startedAt: Date?
    @State private var showServerPicker = false
    @State private var showImportSheet = false
    @State private var showInfo = false
    @State private var infoMessage = "VPN-туннель пока не активирован. Трафик не маршрутизируется."

 
    var body: some View {
        ZStack {
            AppPalette.background.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Group {
                    switch selectedTab {
                    case .home: homeScreen
                    case .profiles: profilesScreen
                    case .settings: settingsScreen
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                bottomBar
            }
        }
        .preferredColorScheme(.dark)
        .confirmationDialog("Выбрать локацию", isPresented: $showServerPicker, titleVisibility: .visible) {
            if subscriptionStore.profiles.isEmpty {
                Button("Добавить подписку") { showImportSheet = true }
            } else {
                ForEach(subscriptionStore.profiles) { profile in
                    Button(profile.name) { selectedServer = profile.name }
                }
            }
            Button("Импорт подписки") { showImportSheet = true }
            Button("Отмена", role: .cancel) {}
        }
        .sheet(isPresented: $showImportSheet) {
            SubscriptionImportView(store: subscriptionStore)
        }
        .alert("VPN-how", isPresented: $showInfo) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(infoMessage)
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(AppPalette.accent.opacity(0.14))
                    .frame(width: 42, height: 42)
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(AppPalette.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("VPN-how")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("PRIVATE CONNECTION")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.7)
                    .foregroundStyle(AppPalette.muted)
            }
            Spacer()
            Button {
                infoMessage = "Xray-core добавлен, но packetFlow-to-Xray adapter и полная интеграция Packet Tunnel ещё не завершены. Трафик пока не маршрутизируется."
                showInfo = true
            } label: {
                Image(systemName: "info")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AppPalette.muted)
                    .frame(width: 38, height: 38)
                    .background(AppPalette.panel, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, 18)
    }

    private var homeScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 19) {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("ТВОЁ СОЕДИНЕНИЕ")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1.6)
                            .foregroundStyle(AppPalette.muted)
                        Text(isConnected ? "Ты под защитой" : (isConnecting ? "Подключаемся…" : "Готов к работе"))
                            .font(.system(size: 25, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        Circle().fill(isConnected ? AppPalette.accent : AppPalette.muted).frame(width: 7, height: 7)
                        Text(isConnected ? "АКТИВНО" : "ОТКЛЮЧЕНО")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(isConnected ? AppPalette.accent : AppPalette.muted)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(AppPalette.panel, in: Capsule())
                }
                connectionCard
                serverCard
                HStack(spacing: 12) {
                    metricCard(title: "СКОРОСТЬ ↓", value: isConnected ? "—" : "0.0", unit: "Мбит/с", icon: "arrow.down")
                    metricCard(title: "СКОРОСТЬ ↑", value: isConnected ? "—" : "0.0", unit: "Мбит/с", icon: "arrow.up")
                }
                demoNotice
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
        }
    }

    private var connectionCard: some View {
        VStack(spacing: 15) {
            ZStack {
                Circle().stroke(AppPalette.accent.opacity(0.08), lineWidth: 1).frame(width: 218, height: 218)
                Circle().stroke(AppPalette.accent.opacity(0.12), lineWidth: 1).frame(width: 178, height: 178)
                Circle()
                    .fill(AppPalette.accent.opacity(isConnected ? 0.13 : 0.06))
                    .frame(width: 142, height: 142)
                    .blur(radius: 2)
                Circle()
                    .stroke(AppPalette.accent.opacity(isConnected ? 0.65 : 0.22), lineWidth: 1.5)
                    .frame(width: 142, height: 142)
                Circle()
                    .fill(LinearGradient(colors: [AppPalette.panel2, AppPalette.panel], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 118, height: 118)
                    .overlay(Circle().stroke(Color.white.opacity(0.07), lineWidth: 1))
                    .shadow(color: AppPalette.accent.opacity(isConnected ? 0.2 : 0.04), radius: 25)
                Image(systemName: isConnected ? "lock.shield.fill" : "power")
                    .font(.system(size: 35, weight: .medium))
                    .foregroundStyle(isConnected ? AppPalette.accent : .white.opacity(0.9))
            }
            .padding(.top, 8)
            .animation(.easeInOut(duration: 0.35), value: isConnected)

            Button(action: toggleConnection) {
                HStack(spacing: 10) {
                    if isConnecting {
                        ProgressView().tint(AppPalette.background)
                    } else {
                        Image(systemName: isConnected ? "stop.fill" : "power")
                            .font(.system(size: 14, weight: .bold))
                    }
                    Text("ПОДКЛЮЧЕНИЕ ПОКА НЕДОСТУПНО")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .tracking(1.1)
                }
                .foregroundStyle(AppPalette.background)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(AppPalette.accent, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            }
            .buttonStyle(.plain)
             .disabled(true)

            HStack(spacing: 6) {
                Image(systemName: "clock")
                if isConnected {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(elapsedText)
                }
            } else {
                Text("Время сессии  00:00:00")
            }
            }
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(AppPalette.muted)
            .padding(.bottom, 3)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 17)
        .background(
            RoundedRectangle(cornerRadius: 27, style: .continuous)
                .fill(LinearGradient(colors: [AppPalette.panel2, AppPalette.panel], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 27).stroke(Color.white.opacity(0.055), lineWidth: 1))
        )
    }

    private var serverCard: some View {
        Button {
            if subscriptionStore.profiles.isEmpty { showImportSheet = true }
            else { showServerPicker = true }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(AppPalette.accent.opacity(0.12)).frame(width: 43, height: 43)
                    Image(systemName: "globe.europe.africa.fill").font(.system(size: 18)).foregroundStyle(AppPalette.accent)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("ЛОКАЦИЯ СЕРВЕРА")
                        .font(.system(size: 9, weight: .bold)).tracking(1.2).foregroundStyle(AppPalette.muted)
                    Text(subscriptionStore.profiles.first(where: { $0.name == selectedServer })?.name ?? (subscriptionStore.profiles.isEmpty ? "Добавь подписку" : selectedServer))
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(AppPalette.muted)
            }
            .padding(15)
            .background(AppPalette.panel, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 19).stroke(Color.white.opacity(0.045), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(isConnected || isConnecting)
    }

    private func metricCard(title: String, value: String, unit: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: icon).foregroundStyle(AppPalette.accent).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 9, weight: .bold)).tracking(0.8).foregroundStyle(AppPalette.muted)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 23, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text(unit).font(.system(size: 10, weight: .medium)).foregroundStyle(AppPalette.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(AppPalette.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var demoNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill").foregroundStyle(AppPalette.accent)
            Text("Xray-core добавлен. Сейчас настраивается связка сетевого расширения iOS и packet-to-SOCKS адаптера. Подключение пока отключено, трафик не проходит через VPN.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppPalette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(AppPalette.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private var profilesScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                pageTitle("Профили", subtitle: "Управляй своими конфигурациями")

                Button {
                    showImportSheet = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "doc.badge.plus")
                            .font(.system(size: 23))
                            .foregroundStyle(AppPalette.accent)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Добавить подписку")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("Импорт HTTPS-ссылки подписки или отдельного профиля")
                                .font(.system(size: 11))
                                .foregroundStyle(AppPalette.muted)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(AppPalette.accent)
                            .font(.system(size: 21))
                    }
                    .padding(17)
                    .background(AppPalette.panel, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                }
                .buttonStyle(.plain)

                if subscriptionStore.profiles.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "square.stack.3d.up")
                            .font(.system(size: 30))
                            .foregroundStyle(AppPalette.muted.opacity(0.7))
                        Text("Пока нет профилей")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Добавь HTTPS-ссылку подписки, чтобы загрузить реальные серверы.")
                            .font(.system(size: 12))
                            .foregroundStyle(AppPalette.muted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                    .background(AppPalette.panel.opacity(0.65), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else {
                    ForEach(subscriptionStore.profiles) { profile in
                        Button {
                            selectedServer = profile.name
                            do {
                                let data = try XrayConfigurationBuilder.makeConfiguration(for: profile)
                                let object = try JSONSerialization.jsonObject(with: data)
                                guard object is [String: Any] else {
                                    throw XrayConfigurationError.invalidShareLink(profile.name)
                                }
                                infoMessage = "Профиль \(profile.name) преобразован в Xray JSON. Размер конфигурации: \(data.count) байт. Это проверка конфигурации, не подключение к серверу."
                            } catch {
                                infoMessage = error.localizedDescription
                            }
                            showInfo = true
                            selectedTab = .home
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "server.rack")
                                    .foregroundStyle(AppPalette.accent)
                                    .frame(width: 38, height: 38)
                                    .background(AppPalette.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(profile.name)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Text("\(profile.protocolType.title) · \(profile.host):\(profile.port)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(AppPalette.muted)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(AppPalette.muted)
                            }
                            .padding(13)
                            .background(AppPalette.panel, in: RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        Task { await subscriptionStore.refreshSubscription() }
                    } label: {
                        Label("Обновить подписку", systemImage: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AppPalette.accent)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(subscriptionStore.isLoading || subscriptionStore.subscriptionURL == nil)
                }
            }
            .padding(20)
        }
    }

    private var settingsScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                pageTitle("Настройки", subtitle: "Параметры приложения")
                settingsRow("Автоподключение", detail: "При запуске приложения", icon: "bolt.fill")
                settingsRow("DNS", detail: "Автоматически", icon: "network")
                settingsRow("Маршрутизация", detail: "По умолчанию", icon: "arrow.triangle.branch")
                settingsRow("Диагностика", detail: "Демо-режим", icon: "waveform.path")
                Text("VPN-how · Версия 0.1.0").font(.system(size: 11, weight: .medium)).foregroundStyle(AppPalette.muted).frame(maxWidth: .infinity).padding(.top, 12)
            }
            .padding(20)
        }
    }

    private func pageTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 27, weight: .bold, design: .rounded)).foregroundStyle(.white)
            Text(subtitle).font(.system(size: 12)).foregroundStyle(AppPalette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    private func settingsRow(_ title: String, detail: String, icon: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(AppPalette.accent).frame(width: 38, height: 38).background(AppPalette.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 11)).foregroundStyle(AppPalette.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(AppPalette.muted)
        }
        .padding(13)
        .background(AppPalette.panel, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                Button { withAnimation(.easeInOut(duration: 0.2)) { selectedTab = tab } } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.icon).font(.system(size: 17, weight: .semibold))
                        Text(tab.rawValue).font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(selectedTab == tab ? AppPalette.accent : AppPalette.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(AppPalette.panel.opacity(0.96))
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1) }
    }

    private var elapsedText: String {
        guard let startedAt else { return "00:00:00" }
        let seconds = max(0, Int(Date().timeIntervalSince(startedAt)))
        return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
    }

    private func toggleConnection() {
        showInfo = true
    }
}
