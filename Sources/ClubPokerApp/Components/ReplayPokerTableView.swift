import ClubPokerCore
import SwiftUI

struct ReplayPokerTableView: View {
    let replay: HandReplayView
    let frame: ReplayFrame
    let heroUserId: Int64
    let fourColorDeck: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let maxSeatIdx = max(1, replay.participants.map(\.seat).max() ?? 1)
            let totalSlots = maxSeatIdx >= 6 ? 9 : (maxSeatIdx >= 2 ? 6 : 2)
            let heroSeatNum = replay.participants.first(where: { $0.userId == heroUserId })?.seat ?? 0
            let geom = computeSeatRingGeometry(
                widthDp: Float(w),
                heightDp: Float(h),
                totalSeats: totalSlots,
                heroSeat: heroSeatNum,
                edgeMarginDp: 6,
                bottomMarginDp: 6,
                isReplay: true
            )
            let isDualReplay = !(replay.boardB?.isEmpty ?? true)
            let isCompactPreview = h < 250 || w < 365
            let cardW: CGFloat = isDualReplay
                ? (isCompactPreview ? 18 : 22)
                : (isCompactPreview ? 22 : 26)
            let cardH: CGFloat = isDualReplay
                ? (isCompactPreview ? 26 : 31)
                : (isCompactPreview ? 31 : 37)
            let dealtCountA = frame.boardA.compactMap { $0 }.count
            let participantsBySeat = Dictionary(uniqueKeysWithValues: replay.participants.map { ($0.seat, $0) })

            ZStack(alignment: .topLeading) {
                // Stadium Felt Oval matching PortraitPokerFeltView
                stadiumTableBackground(width: w, height: h)

                // Center Pot + Community Board + Rabbit Hunt
                VStack(spacing: isCompactPreview ? 2 : (isDualReplay ? 3 : 4)) {
                    Text("POT \(frame.potTotal)")
                        .font(.system(size: isCompactPreview ? 9.5 : 10.5, weight: .heavy))
                        .foregroundStyle(PokerColors.gold)
                        .padding(.horizontal, isCompactPreview ? 8 : 10)
                        .padding(.vertical, isCompactPreview ? 1.5 : 2.5)
                        .background(Color.black.opacity(0.60), in: Capsule())
                        .overlay(Capsule().strokeBorder(PokerColors.goldSoft, lineWidth: 1))

                    HStack(spacing: 2) {
                        if frame.hasBoardB {
                            Text("R1")
                                .font(.system(size: 8.5, weight: .heavy))
                                .foregroundStyle(PokerColors.gold)
                                .frame(width: 14)
                        }
                        ForEach(0..<5, id: \.self) { i in
                            let card = i < frame.boardA.count ? frame.boardA[i] : nil
                            let rabbitIdx = i - dealtCountA
                            let rabbit = (card == nil && rabbitIdx >= 0 && rabbitIdx < frame.rabbitHunt.count)
                                ? frame.rabbitHunt[rabbitIdx]
                                : nil
                            if let card {
                                PlayingCardView(
                                    card: card,
                                    width: cardW,
                                    height: cardH,
                                    fourColorDeck: fourColorDeck
                                )
                            } else if let rabbit {
                                PlayingCardView(
                                    card: rabbit,
                                    width: cardW,
                                    height: cardH,
                                    dimmed: true,
                                    fourColorDeck: fourColorDeck
                                )
                            } else {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                                    .frame(width: cardW, height: cardH)
                            }
                        }
                    }

                    if frame.hasBoardB {
                        HStack(spacing: 2) {
                            Text("R2")
                                .font(.system(size: 8.5, weight: .heavy))
                                .foregroundStyle(PokerColors.gold)
                                .frame(width: 14)
                            ForEach(0..<5, id: \.self) { i in
                                let card = i < frame.boardB.count ? frame.boardB[i] : nil
                                if let card {
                                    PlayingCardView(
                                        card: card,
                                        width: cardW,
                                        height: cardH,
                                        fourColorDeck: fourColorDeck
                                    )
                                } else {
                                    Spacer().frame(width: cardW, height: cardH)
                                }
                            }
                        }
                    }
                }
                .position(x: w / 2, y: h / 2)

                // Seats + Street Bet Chip Pills
                let hasAnyWinner = frame.seats.values.contains { $0.wonAmount > 0 }
                ForEach(geom.seats, id: \.visualSlot) { pos in
                    let seatIdx = (pos.visualSlot + heroSeatNum) % totalSlots
                    if let st = frame.seats[seatIdx] {
                        let participant = participantsBySeat[seatIdx]
                        let isActing = !hasAnyWinner && frame.actingSeat == seatIdx
                        let hasShowdownReveal = (participant?.revealedMask ?? 0) != 0

                        seatPod(
                            st: st,
                            seatIdx: seatIdx,
                            pos: pos,
                            geom: geom,
                            totalSlots: totalSlots,
                            isActing: isActing,
                            hasShowdownReveal: hasShowdownReveal,
                            hasAnyWinner: hasAnyWinner,
                            avatarId: participant?.avatarId
                        )
                        .position(x: CGFloat(pos.centerX), y: CGFloat(pos.centerY))

                        if !hasAnyWinner || st.wonAmount > 0 {
                            seatActionBadge(st: st, hasAnyWinner: hasAnyWinner)
                                .position(x: CGFloat(pos.centerX), y: CGFloat(pos.centerY) + 1)
                                .zIndex(10)
                        }

                        if st.streetBet > 0 && !hasAnyWinner {
                            let betCenter = computeBetChipCenter(
                                pos: pos,
                                geom: geom,
                                heroInDock: false,
                                hasDualBoard: frame.hasBoardB,
                                isReplay: true
                            )
                            betChipPill(amount: st.streetBet)
                                .position(x: CGFloat(betCenter.x), y: CGFloat(betCenter.y))
                                .zIndex(6)
                        }
                    }
                }
            }
        }
    }

    private func stadiumTableBackground(width: CGFloat, height: CGFloat) -> some View {
        Canvas { context, size in
            let padX = size.width * 0.065
            let padY = size.height * 0.045
            let ovalW = max(40, size.width - padX * 2)
            let ovalH = max(40, size.height - padY * 2)
            let corner = min(ovalW, ovalH) * 0.46

            let railRect = CGRect(x: padX - 7, y: padY - 7, width: ovalW + 14, height: ovalH + 14)
            context.fill(
                Path(roundedRect: railRect, cornerRadius: corner + 7),
                with: .color(PokerColors.railWood)
            )

            let trimRect = CGRect(x: padX - 2, y: padY - 2, width: ovalW + 4, height: ovalH + 4)
            context.stroke(
                Path(roundedRect: trimRect, cornerRadius: corner + 2),
                with: .color(PokerColors.goldSoft),
                lineWidth: 1.5
            )

            let feltRect = CGRect(x: padX, y: padY, width: ovalW, height: ovalH)
            context.fill(
                Path(roundedRect: feltRect, cornerRadius: corner),
                with: .radialGradient(
                    Gradient(colors: [PokerColors.feltCenter, PokerColors.feltEdge]),
                    center: CGPoint(x: size.width / 2, y: size.height / 2),
                    startRadius: 0,
                    endRadius: max(ovalW, ovalH) * 0.65
                )
            )

            let inset: CGFloat = 10
            if ovalW > inset * 3 && ovalH > inset * 3 {
                let innerRect = CGRect(
                    x: padX + inset,
                    y: padY + inset,
                    width: ovalW - inset * 2,
                    height: ovalH - inset * 2
                )
                context.stroke(
                    Path(roundedRect: innerRect, cornerRadius: max(8, corner - inset)),
                    with: .color(PokerColors.gold.opacity(0.10)),
                    lineWidth: 1.0
                )
            }
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }

    private func seatPod(
        st: ReplaySeatState,
        seatIdx: Int,
        pos: SeatPosition,
        geom: SeatRingGeometry,
        totalSlots: Int,
        isActing: Bool,
        hasShowdownReveal: Bool,
        hasAnyWinner: Bool = false,
        avatarId: String?
    ) -> some View {
        let compactSeats = totalSlots >= 7
        let isFourPlusCards = st.holeCards.count >= 4
        let cardW: CGFloat = isFourPlusCards ? (compactSeats ? 14 : 16) : (compactSeats ? 16 : 19)
        let cardH: CGFloat = isFourPlusCards ? (compactSeats ? 19 : 22) : (compactSeats ? 22 : 26)
        let showCards = !st.holeCards.isEmpty && !(st.folded && !hasShowdownReveal)
        let podWidth: CGFloat = compactSeats ? 60 : 70

        return ZStack(alignment: .center) {
            // Avatar + Nameplate anchored directly at (pos.centerX, pos.centerY)
            VStack(spacing: 1) {
                ZStack(alignment: .topTrailing) {
                    PokerAvatarBadge(
                        avatarId: avatarId,
                        displayName: st.displayName,
                        size: compactSeats ? 20 : 22,
                        borderColor: st.wonAmount > 0 ? PokerColors.gold : (isActing ? PokerColors.signalGood : nil)
                    )

                    if replay.dealerSeat == seatIdx {
                        Text("D")
                            .font(.system(size: 7.5, weight: .heavy))
                            .foregroundStyle(.black)
                            .frame(width: 13, height: 13)
                            .background(Color.white, in: Circle())
                            .overlay(Circle().strokeBorder(Color.black, lineWidth: 1))
                            .offset(x: 4, y: -3)
                    }
                }

                VStack(spacing: 0.5) {
                    Text(st.displayName)
                        .font(.system(size: compactSeats ? 8.5 : 9.5, weight: .semibold))
                        .foregroundStyle(PokerColors.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text("\(st.stack)")
                        .font(.system(size: compactSeats ? 8.5 : 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(PokerColors.gold)
                        .lineLimit(1)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 1.5)
                .frame(maxWidth: podWidth)
                .background(Color(hex: 0x0B1C16).opacity(0.88), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            st.wonAmount > 0 ? PokerColors.gold : (isActing ? PokerColors.signalGood : PokerColors.surfaceElevated),
                            lineWidth: (st.wonAmount > 0 || isActing) ? 1.5 : 1
                        )
                )
            }

            // Compact Hole Cards positioned strictly above avatar (hidden when folded without showdown reveal)
            if showCards {
                HStack(spacing: isFourPlusCards ? 1 : 1.5) {
                    ForEach(Array(st.holeCards.prefix(4).enumerated()), id: \.offset) { _, card in
                        PlayingCardView(
                            card: card,
                            width: cardW,
                            height: cardH,
                            fourColorDeck: fourColorDeck
                        )
                    }
                }
                .offset(y: -(cardH + 8))
            }
        }
        .frame(width: podWidth)
        .opacity(st.folded ? 0.45 : 1.0)
    }

    @ViewBuilder
    private func seatActionBadge(st: ReplaySeatState, hasAnyWinner: Bool) -> some View {
        if st.wonAmount > 0 {
            Text("+\(st.wonAmount)")
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(PokerColors.emeraldAction, in: Capsule())
                .overlay(Capsule().strokeBorder(PokerColors.gold, lineWidth: 1))
        } else if !hasAnyWinner, let actionLabel = st.actionLabel {
            let badgeColor: Color = {
                if actionLabel.hasPrefix("FOLD") || actionLabel.hasPrefix("AUTO FOLD") { return PokerColors.crimsonFold }
                if actionLabel.hasPrefix("RAISE") || actionLabel.hasPrefix("BET") { return PokerColors.emeraldAction }
                if actionLabel.hasPrefix("CALL") { return PokerColors.callSlate }
                return Color(hex: 0x475569)
            }()
            Text(actionLabel)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(badgeColor, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.75))
        }
    }

    private func betChipPill(amount: Int64) -> some View {
        HStack(spacing: 3) {
            ZStack {
                Circle()
                    .fill(PokerColors.gold)
                    .frame(width: 9, height: 9)
                Circle()
                    .strokeBorder(Color.white, lineWidth: 1)
                    .frame(width: 4.5, height: 4.5)
            }
            Text("\(amount)")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 5.5)
        .padding(.vertical, 1.5)
        .background(PokerColors.deepBg.opacity(0.86), in: Capsule())
        .overlay(Capsule().strokeBorder(PokerColors.gold.opacity(0.7), lineWidth: 1))
    }
}
