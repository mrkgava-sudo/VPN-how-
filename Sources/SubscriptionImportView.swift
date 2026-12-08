import SwiftUI

struct SubscriptionImportView: View {
    @ObservedObject var store: SubscriptionStore
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var showRemoveConfirmation = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.035, green: 0.047, blue: 0.075).ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Импорт серверов")
                                .font(.system(size: 27, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Вставь свою HTTPS-ссылку подписки. VPN-how загрузит список серверов и сохранит ссылку для обновления.")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.58))
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text("HTTPS-ССЫЛКА ПОДПИСКИ ИЛИ КОНФИГУРАЦИЯ")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(1.2)
                                .foregroundStyle(.white.opacity(0.55))
                            TextEditor(text: $input)
                                .scrollContentBackground(.hidden)
                                .foregroundStyle(.white)
                                .font(.system(size: 13, design: .monospaced))
                                .frame(minHeight: 125)
                                .padding(9)
                                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))
                        }

                        Button {
                            Task {
                                await store.importSubscription(input)
                                if store.lastError == nil && !store.profiles.isEmpty {
                                    dismiss()
                                }
                            }
                        } label: {
                            HStack {
                                if store.isLoading {
                                    ProgressView().tint(Color(red: 0.035, green: 0.047, blue: 0.075))
                                } else {
                                    Image(systemName: "arrow.down.circle.fill")
                                }
                                Text(store.isLoading ? "ЗАГРУЖАЕМ…" : "ИМПОРТИРОВАТЬ")
                                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                                    .tracking(1)
                            }
                            .foregroundStyle(Color(red: 0.035, green: 0.047, blue: 0.075))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Color(red: 0.38, green: 0.83, blue: 0.69), in: RoundedRectangle(cornerRadius: 15))
                        }
                        .disabled(store.isLoading || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if let error = store.lastError {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if let url = store.subscriptionURL {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("ТЕКУЩАЯ ПОДПИСКА")
                                    .font(.system(size: 10, weight: .bold))
                                    .tracking(1.2)
                                    .foregroundStyle(.white.opacity(0.55))
                                Text(url)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.7))
                                    .lineLimit(3)
                                HStack {
                                    Button {
                                        Task { await store.refreshSubscription() }
                                    } label: {
                                        Label("Обновить", systemImage: "arrow.clockwise")
                                    }
                                    .disabled(store.isLoading)
                                    Spacer()
                                    Button(role: .destructive) {
                                        showRemoveConfirmation = true
                                    } label: {
                                        Label("Удалить", systemImage: "trash")
                                    }
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .tint(Color(red: 0.38, green: 0.83, blue: 0.69))
                            }
                            .padding(15)
                            .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 15))
                        }

                        Text("Поддерживаются HTTPS-подписки с VLESS, VMess, Trojan, Shadowsocks, Hysteria2 и SOCKS-ссылками. После импорта серверы появятся в списке профилей. HTTP-ссылки не принимаются. Сам импорт ещё не означает, что VPN-туннель подключён.")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.48))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Профили")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                        .tint(Color(red: 0.38, green: 0.83, blue: 0.69))
                }
            }
            .confirmationDialog("Удалить подписку?", isPresented: $showRemoveConfirmation, titleVisibility: .visible) {
                Button("Удалить подписку и профили", role: .destructive) { store.removeSubscription() }
                Button("Отмена", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
    }
}
