import ClubPokerCore
import SwiftUI

/// Floating bottom-edge thumb-zone chat entry point:
/// - Tap opens the compact one-handed chat drawer.
/// - Long-press or swipe up toggles the zero-modal quick-reaction bar.
/// - Horizontal drag past center snaps between bottom-right and bottom-left.
/// - Displays unread badge and auto-fading incoming text preview pill (unless muted).
struct FloatingChatOverlayView: View {
    let bottomPadding: CGFloat
    let onLeft: Bool
    let unreadCount: Int
    let chatMuted: Bool
    let previewMessage: ChatMessageUi?
    let chatOpen: Bool
    let hapticsEnabled: Bool
    let onSnapSide: (Bool) -> Void
    let onOpenChat: () -> Void
    let onDismissPreview: () -> Void
    let onSendReaction: (PresetReaction) -> Void

    @State private var quickReactExpanded = false
    @State private var dragOffsetX: CGFloat = 0
    @State private var swipeUpTriggered = false

    private let fabSize: CGFloat = 46
    private let edgePadding: CGFloat = 12
    private let swipeUpThreshold: CGFloat = 28

    var body: some View {
        GeometryReader { geo in
            let maxTravel = max(120, geo.size.width - fabSize - edgePadding * 2)
            let snapThreshold = max(80, maxTravel * 0.45)

            ZStack(alignment: onLeft ? .bottomLeading : .bottomTrailing) {
                // Tap-outside backdrop ONLY when quick-reaction bar is open so felt touches pass through at rest.
                if quickReactExpanded {
                    Color.black.opacity(0.001)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.14)) {
                                quickReactExpanded = false
                            }
                        }
                }

                VStack(alignment: onLeft ? .leading : .trailing, spacing: 8) {
                    if quickReactExpanded {
                        QuickReactionBarView(
                            maxWidth: max(200, geo.size.width - edgePadding * 2),
                            hapticsEnabled: hapticsEnabled,
                            onSelect: { reaction in
                                onSendReaction(reaction)
                                withAnimation(.easeOut(duration: 0.14)) {
                                    quickReactExpanded = false
                                }
                            }
                        )
                        .transition(.scale(scale: 0.9, anchor: onLeft ? .bottomLeading : .bottomTrailing).combined(with: .opacity))
                    }

                    HStack(alignment: .center, spacing: 8) {
                        let showPreview = previewMessage != nil && !chatMuted && !chatOpen && !quickReactExpanded
                        let maxPreviewW = max(120, geo.size.width - fabSize - edgePadding * 2 - 12)

                        if !onLeft, showPreview, let previewMessage {
                            ChatPreviewPillView(
                                message: previewMessage,
                                maxWidth: min(220, maxPreviewW),
                                onTap: {
                                    onDismissPreview()
                                    onOpenChat()
                                },
                                onDismiss: onDismissPreview
                            )
                            .transition(.scale(scale: 0.92, anchor: .trailing).combined(with: .opacity))
                        }

                        fabButton(maxTravel: maxTravel, snapThreshold: snapThreshold)

                        if onLeft, showPreview, let previewMessage {
                            ChatPreviewPillView(
                                message: previewMessage,
                                maxWidth: min(220, maxPreviewW),
                                onTap: {
                                    onDismissPreview()
                                    onOpenChat()
                                },
                                onDismiss: onDismissPreview
                            )
                            .transition(.scale(scale: 0.92, anchor: .leading).combined(with: .opacity))
                        }
                    }
                }
                .padding(.horizontal, edgePadding)
                .padding(.bottom, bottomPadding)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: onLeft ? .bottomLeading : .bottomTrailing)
        }
        .onChange(of: chatOpen) { _, open in
            if open {
                quickReactExpanded = false
            }
        }
        .animation(.easeOut(duration: 0.16), value: quickReactExpanded)
        .animation(.easeOut(duration: 0.18), value: previewMessage?.id)
    }

    private func fabButton(maxTravel: CGFloat, snapThreshold: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            Circle()
                .fill(Color(argb: 0xE60D211A))
                .frame(width: fabSize, height: fabSize)
                .overlay(
                    Circle().strokeBorder(
                        quickReactExpanded ? Color.white : PokerColors.gold,
                        lineWidth: 1.5
                    )
                )
                .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
                .overlay(
                    Image(systemName: chatMuted ? "bell.slash.fill" : "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(chatMuted ? PokerColors.textMuted : PokerColors.gold)
                )

            if unreadCount > 0 && !chatMuted {
                let badgeLabel = unreadCount > 9 ? "9+" : "\(unreadCount)"
                Text(badgeLabel)
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(PokerColors.crimsonFold, in: Capsule())
                    .overlay(Capsule().strokeBorder(PokerColors.gold, lineWidth: 1))
                    .offset(x: 3, y: -3)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .offset(x: dragOffsetX)
        .contentShape(Circle())
        .onTapGesture {
            if quickReactExpanded {
                withAnimation(.easeOut(duration: 0.14)) {
                    quickReactExpanded = false
                }
            } else {
                onOpenChat()
            }
        }
        .onLongPressGesture(minimumDuration: 0.42) {
            PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                quickReactExpanded.toggle()
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if !swipeUpTriggered && dy < -swipeUpThreshold && abs(dy) > abs(dx) * 1.25 {
                        swipeUpTriggered = true
                        dragOffsetX = 0
                        PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                            quickReactExpanded = true
                        }
                        return
                    }
                    guard !swipeUpTriggered else { return }
                    if quickReactExpanded && abs(dx) > 12 {
                        quickReactExpanded = false
                    }
                    if onLeft {
                        dragOffsetX = min(maxTravel, max(-20, dx))
                    } else {
                        dragOffsetX = max(-maxTravel, min(20, dx))
                    }
                }
                .onEnded { value in
                    defer {
                        swipeUpTriggered = false
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                            dragOffsetX = 0
                        }
                    }
                    guard !swipeUpTriggered else { return }
                    let dx = value.translation.width
                    let movedRightToLeft = !onLeft && dx < -snapThreshold
                    let movedLeftToRight = onLeft && dx > snapThreshold
                    if movedRightToLeft || movedLeftToRight {
                        PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                        onSnapSide(!onLeft)
                    }
                }
        )
        .accessibilityLabel("Table Chat")
    }
}

private struct QuickReactionBarView: View {
    let maxWidth: CGFloat
    let hapticsEnabled: Bool
    let onSelect: (PresetReaction) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(PresetReaction.allCases.filter { !$0.isAnimatedSticker }) { reaction in
                    Button {
                        PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                        onSelect(reaction)
                    } label: {
                        Text(reaction.label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(hex: 0x173529), in: Capsule())
                            .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .frame(maxWidth: min(328, maxWidth))
        .background(Color(argb: 0xF20D211A), in: Capsule())
        .overlay(Capsule().strokeBorder(PokerColors.gold, lineWidth: 1.2))
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
    }
}

private struct ChatPreviewPillView: View {
    let message: ChatMessageUi
    let maxWidth: CGFloat
    let onTap: () -> Void
    let onDismiss: () -> Void

    @State private var swipeX: CGFloat = 0

    var body: some View {
        Button(action: onTap) {
            (
                Text("\(message.senderName): ")
                    .fontWeight(.bold)
                    .foregroundColor(PokerColors.gold) +
                Text(message.text)
                    .foregroundColor(.white)
            )
            .font(.system(size: 12))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(maxWidth: maxWidth, alignment: .leading)
            .background(Color(argb: 0xEA0D211A), in: Capsule())
            .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.85), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
        .offset(x: swipeX)
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    swipeX = value.translation.width
                }
                .onEnded { value in
                    if abs(value.translation.width) > 40 {
                        onDismiss()
                    }
                    swipeX = 0
                }
        )
    }
}

/// Compact thumb-first table chat drawer (~48% screen height) keeping the live felt visible above.
struct OneHandedChatSheetView: View {
    let messages: [ChatMessageUi]
    let heroUserId: Int64
    let isHeroTurn: Bool
    let chatMuted: Bool
    let hapticsEnabled: Bool
    let blockedCount: Int
    let onToggleMute: (Bool) -> Void
    let onDismiss: () -> Void
    let onSendText: (String) -> Void
    let onSendReaction: (PresetReaction) -> Void
    let onReportMessage: (ChatMessageUi) async -> Result<Int64, Error>
    let onBlockUser: (Int64) async -> Result<Void, Error>
    let onUnblockAll: () async -> Void

    @State private var draft = ""
    @State private var turnPulse = false
    @State private var moderationFeedback: String? = nil
    @State private var pickerOpen = false

    var body: some View {
        VStack(spacing: 8) {
            // Header: Title + "Your turn • Tap to act" guard + Mute toggle
            HStack(spacing: 8) {
                Text("Table Chat")
                    .font(PokerTypography.titleMedium)
                    .fontWeight(.bold)
                    .foregroundStyle(PokerColors.textPrimary)

                Spacer()

                if isHeroTurn {
                    Button(action: onDismiss) {
                        Text("Your turn • Tap to act")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(PokerColors.onGold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PokerColors.gold, in: Capsule())
                    }
                    .opacity(turnPulse ? 1.0 : 0.65)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true)) {
                            turnPulse = true
                        }
                    }
                    .onDisappear {
                        turnPulse = false
                    }
                }

                Button {
                    onToggleMute(!chatMuted)
                } label: {
                    Image(systemName: chatMuted ? "bell.slash.fill" : "bell.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(chatMuted ? PokerColors.crimsonFold : PokerColors.gold)
                        .frame(width: 34, height: 34)
                }
                .accessibilityLabel(chatMuted ? "Unmute Chat" : "Mute Chat")

                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(PokerColors.textMuted)
                        .frame(width: 34, height: 34)
                }
                .accessibilityLabel("Close Chat")
            }

            if blockedCount > 0 || moderationFeedback != nil {
                HStack(spacing: 8) {
                    if let feedback = moderationFeedback {
                        Text(feedback)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PokerColors.signalGood)
                            .lineLimit(1)
                    }
                    Spacer()
                    if blockedCount > 0 {
                        Button {
                            Task {
                                await onUnblockAll()
                                moderationFeedback = "Unblocked all players."
                            }
                        } label: {
                            Text("\(blockedCount) blocked • Unblock")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(PokerColors.gold)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(PokerColors.goldSoft, in: Capsule())
                        }
                    }
                }
            }

            // Middle: Bubble message feed (auto-scrolls to newest)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if messages.isEmpty {
                            Text("No messages yet. Say hi to the table!")
                                .font(.system(size: 13))
                                .foregroundStyle(PokerColors.textMuted)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, 36)
                        } else {
                            ForEach(messages) { msg in
                                let isHero = heroUserId != 0 && msg.senderUserId == heroUserId
                                ChatBubbleRowView(
                                    message: msg,
                                    isHero: isHero,
                                    onReport: {
                                        Task {
                                            let res = await onReportMessage(msg)
                                            if case .success = res {
                                                moderationFeedback = "Reported \(msg.senderName). Thank you."
                                            }
                                        }
                                    },
                                    onBlock: {
                                        Task {
                                            let res = await onBlockUser(msg.senderUserId)
                                            if case .success = res {
                                                moderationFeedback = "Blocked \(msg.senderName)."
                                            }
                                        }
                                    }
                                )
                                .id(msg.id)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: .infinity)
                .onAppear {
                    if let lastId = messages.last?.id {
                        proxy.scrollTo(lastId, anchor: .bottom)
                    }
                }
                .onChange(of: messages.last?.id) { _, lastId in
                    guard let lastId else { return }
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(lastId, anchor: .bottom)
                    }
                }
            }

            // Thumb-zone Quick-Send Strip: Compact 1-tap reactions & banter
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PresetReaction.allCases.filter { !$0.isAnimatedSticker }) { reaction in
                        QuickChatChipView(label: reaction.label, isAccent: true) {
                            PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                            onSendReaction(reaction)
                        }
                    }
                    ForEach(ChatQuickReplies.banterPhrases, id: \.self) { phrase in
                        QuickChatChipView(label: phrase, isAccent: false) {
                            PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                            onSendText(phrase)
                        }
                    }
                }
            }

            if pickerOpen {
                PokerStickerGridTrayView(
                    hapticsEnabled: hapticsEnabled,
                    onSendReaction: { reaction in
                        onSendReaction(reaction)
                        withAnimation(.easeOut(duration: 0.14)) {
                            pickerOpen = false
                        }
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Bottom Compose Bar
            HStack(spacing: 8) {
                Button {
                    PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                    withAnimation(.easeOut(duration: 0.18)) {
                        pickerOpen.toggle()
                    }
                } label: {
                    Image(systemName: pickerOpen ? "keyboard" : "face.smiling.inverse")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(pickerOpen ? PokerColors.onGold : PokerColors.gold)
                        .frame(width: 38, height: 38)
                        .background(pickerOpen ? PokerColors.gold : Color(hex: 0x173026), in: Circle())
                        .overlay(Circle().strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
                }
                .accessibilityLabel("Stickers and trolling reactions")

                TextField("Message table...", text: $draft)
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(hex: 0x0E1D17), in: Capsule())
                    .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.45), lineWidth: 1))
                    .submitLabel(.send)
                    .onChange(of: draft) { _, newVal in
                        if newVal.count > 120 { draft = String(newVal.prefix(120)) }
                    }
                    .onSubmit {
                        sendDraft()
                    }

                let canSend = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button(action: sendDraft) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(canSend ? PokerColors.onGold : PokerColors.textMuted)
                        .frame(width: 40, height: 40)
                        .background(canSend ? PokerColors.gold : Color(hex: 0x173026), in: Circle())
                }
                .disabled(!canSend)
            }
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(PokerColors.surfaceDark)
    }

    private func sendDraft() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
        onSendText(trimmed)
        draft = ""
    }
}

private struct QuickChatChipView: View {
    let label: String
    let isAccent: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isAccent ? PokerColors.gold : PokerColors.textPrimary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    isAccent ? Color(hex: 0x18382B) : Color(hex: 0x10241D),
                    in: Capsule()
                )
                .overlay(
                    Capsule().strokeBorder(
                        isAccent ? PokerColors.gold.opacity(0.45) : PokerColors.textMuted.opacity(0.35),
                        lineWidth: 1
                    )
                )
        }
    }
}

private struct ChatBubbleRowView: View {
    let message: ChatMessageUi
    let isHero: Bool
    let onReport: () -> Void
    let onBlock: () -> Void

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    var body: some View {
        let timeText = message.timestampMs > 0
            ? Self.timeFormatter.string(from: Date(timeIntervalSince1970: Double(message.timestampMs) / 1000.0))
            : ""

        HStack {
            if isHero { Spacer(minLength: 40) }

            VStack(alignment: .leading, spacing: 2) {
                if !isHero || !timeText.isEmpty {
                    HStack(spacing: 6) {
                        if !isHero {
                            Text(message.senderName)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(PokerColors.gold)
                                .lineLimit(1)
                        }
                        if !timeText.isEmpty {
                            Text(timeText)
                                .font(.system(size: 10))
                                .foregroundStyle(PokerColors.textMuted)
                        }
                        if !isHero && message.senderUserId > 0 {
                            Spacer(minLength: 4)
                            Menu {
                                Button {
                                    onReport()
                                } label: {
                                    Label("Report Message", systemImage: "flag")
                                }
                                Button(role: .destructive) {
                                    onBlock()
                                } label: {
                                    Label("Block \(message.senderName)", systemImage: "hand.raised.slash")
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(PokerColors.textMuted)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 2)
                            }
                            .accessibilityLabel("Message options")
                        }
                    }
                }

                if let sticker = PresetReaction.fromLabel(message.text), sticker.isAnimatedSticker {
                    AnimatedPokerStickerView(sticker: sticker, compact: false)
                        .padding(.vertical, 2)
                } else {
                    Text(message.text)
                        .font(.system(size: 13, weight: message.isReaction ? .bold : .regular))
                        .foregroundStyle(message.isReaction ? PokerColors.gold : .white)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .frame(maxWidth: 270, alignment: .leading)
            .background(
                isHero ? Color(argb: 0x33D4AF37) : Color(hex: 0x132921),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isHero ? PokerColors.gold.opacity(0.48) : Color.white.opacity(0.20),
                        lineWidth: 1
                    )
            )

            if !isHero { Spacer(minLength: 40) }
        }
    }
}

private struct PokerStickerGridTrayView: View {
    let hapticsEnabled: Bool
    let onSendReaction: (PresetReaction) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        let stickers = PresetReaction.allCases.filter { $0.isAnimatedSticker }
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(stickers) { sticker in
                Button {
                    PokerFeedbackEngine.shared.playDetent(playHaptic: hapticsEnabled)
                    onSendReaction(sticker)
                } label: {
                    AnimatedPokerStickerView(sticker: sticker, compact: true)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 2)
                        .background(Color(hex: 0x0E1D17), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(PokerColors.gold.opacity(0.35), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(Color(hex: 0x0B1611), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PokerColors.gold.opacity(0.28), lineWidth: 1)
        )
    }
}

struct AnimatedPokerStickerView: View {
    let sticker: PresetReaction
    let compact: Bool
    @State private var animate = false

    var body: some View {
        let emojiSize: CGFloat = compact ? 20 : 28
        let titleSize: CGFloat = compact ? 8.5 : 11.5

        VStack(spacing: 3) {
            Text(sticker.label)
                .font(.system(size: emojiSize))
                .scaleEffect(animate ? 1.12 : 0.94)
                .rotationEffect(.degrees(rotationAngle))
                .offset(y: yOffset)
                .animation(.easeInOut(duration: animDuration).repeatForever(autoreverses: true), value: animate)

            if let title = sticker.stickerTitle {
                Text(title.uppercased())
                    .font(.system(size: titleSize, weight: .heavy))
                    .foregroundStyle(PokerColors.gold)
                    .tracking(0.4)
                    .lineLimit(1)
            }
        }
        .onAppear { animate = true }
    }

    private var rotationAngle: Double {
        switch sticker {
        case .stickerBluffBusted, .stickerTankClock, .stickerIceCold, .stickerRipStack: return animate ? 7 : -7
        case .stickerDonation: return animate ? -6 : 6
        default: return 0
        }
    }

    private var yOffset: CGFloat {
        switch sticker {
        case .stickerShipIt, .stickerRiverMagic, .stickerOneTime: return animate ? -4 : 2
        case .stickerHooked, .stickerDrama, .stickerDinnerTime, .stickerPrinter: return animate ? -3 : 1
        default: return 0
        }
    }

    private var animDuration: Double {
        switch sticker {
        case .stickerTankClock, .stickerIceCold: return 0.35
        case .stickerBluffBusted, .stickerRipStack: return 0.42
        default: return 0.65
        }
    }
}

struct SeatAnimatedStickerPillView: View {
    let sticker: PresetReaction
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 4) {
            Text(sticker.label)
                .font(.system(size: 12))
                .scaleEffect(pulse ? 1.18 : 0.92)
            if let title = sticker.stickerTitle {
                Text(title)
                    .font(.system(size: 9.5, weight: .heavy))
                    .foregroundStyle(Color.black)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(PokerColors.gold, in: Capsule())
        .shadow(color: PokerColors.gold.opacity(0.55), radius: pulse ? 6 : 2)
        .animation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true), value: pulse)
        .onAppear { pulse = true }
    }
}
