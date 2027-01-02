import SwiftUI
import TreidifyCore

/// Community feed with the moderation App Review expects (guideline 1.2): content filter on the server, report on
/// every post and comment, block users (hides their content both ways), guidelines, and contact details.
struct CommunityView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<FeedResponse> = .idle
    @State private var composing = false
    @State private var reporting: ReportTarget?
    @State private var blockTarget: FeedPost.Author?
    @State private var commentingOn: FeedPost?

    var body: some View {
        ScreenScroll(refresh: load) {
            Card {
                Text("Share ideas and setups with other traders. Be respectful; no signals for sale, promotion or contact details. Report anything that breaks the rules.").font(.footnote).foregroundStyle(Theme.text2)
                HStack {
                    if let u = state.value.flatMap({ URL(string: $0.guidelinesUrl) }) { Link("Community rules", destination: u) }
                    Spacer()
                    Button("Blocked people") { app.push(.blocked) }
                    if app.me?.access.staff == true || app.me?.access.owner == true { Button("Reports") { app.push(.moderation) }.padding(.leading, 8) }
                }
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            }
            LoadableView(state: state, retry: load) { f in
                if f.posts.isEmpty { EmptyStateView(icon: "bubble.left.and.bubble.right", title: "No posts yet", message: "Start the conversation.") }
                ForEach(f.posts) { p in
                    PostCard(post: p, mine: p.author.id == app.me?.user.id,
                             like: { like(p) }, comment: { commentingOn = p },
                             report: { reporting = ReportTarget(type: "post", id: p.id) },
                             reportComment: { c in reporting = ReportTarget(type: "comment", id: c.id) },
                             block: { blockTarget = p.author }, delete: { delete(p) })
                }
            }
        }
        .screen("Community")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { composing = true } label: { Image(systemName: "square.and.pencil") }.accessibilityLabel("New post") } }
        .task { if state.value == nil { await load() } }
        .sheet(isPresented: $composing) { ComposeView(title: "New post") { text in try await APIClient.shared.send(API.post(text: text)); await load() } }
        .sheet(item: $commentingOn) { p in ComposeView(title: "Reply to \(p.author.name)") { text in try await APIClient.shared.send(API.comment(post: p.id, text: text)); await load() } }
        .sheet(item: $reporting) { t in ReportView(target: t) { await load() } }
        .confirmationDialog("Block \(blockTarget?.name ?? "")?", isPresented: Binding(get: { blockTarget != nil }, set: { if !$0 { blockTarget = nil } }), titleVisibility: .visible) {
            Button("Block", role: .destructive) { if let a = blockTarget { block(a) } }
        } message: { Text("You won’t see each other’s posts or comments. You can unblock in Community › Blocked people.") }
    }

    private func load() async { await $state.run { try await APIClient.shared.send(API.community, as: FeedResponse.self) } }

    private func like(_ p: FeedPost) {
        Haptics.tap()
        Task { try? await APIClient.shared.send(API.like(post: p.id)); await load() }
    }
    private func delete(_ p: FeedPost) {
        Task { do { try await APIClient.shared.send(API.deletePost(p.id)); await load() } catch { app.toast = error.localizedDescription } }
    }
    private func block(_ a: FeedPost.Author) {
        Task {
            do { try await APIClient.shared.send(API.block(user: a.id)); Haptics.success(); app.toast = "\(a.name) is blocked"; await load() }
            catch { app.toast = error.localizedDescription }
        }
    }
}

struct ReportTarget: Identifiable { let type: String; let id: String }

struct PostCard: View {
    let post: FeedPost
    let mine: Bool
    let like: () -> Void
    let comment: () -> Void
    let report: () -> Void
    let reportComment: (FeedPost.Comment) -> Void
    let block: () -> Void
    let delete: () -> Void
    @State private var confirmDelete = false

    var body: some View {
        Card {
            HStack(alignment: .top) {
                Avatar(name: post.author.name, virtual: post.author.virtual)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(post.author.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        if post.author.virtual { Badge(text: "AI analyst", color: Theme.ice, icon: "sparkles") }
                    }
                    Text([post.author.handle.map { "@\($0)" }, Fmt.relative(post.createdAt)].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.text3)
                }
                Spacer()
                Menu {
                    if mine { Button("Delete post", role: .destructive) { confirmDelete = true } }
                    else {
                        Button { report() } label: { Label("Report post", systemImage: "flag") }
                        if !post.author.virtual { Button(role: .destructive) { block() } label: { Label("Block \(post.author.name)", systemImage: "hand.raised") } }
                    }
                } label: { Image(systemName: "ellipsis").foregroundStyle(Theme.text3).frame(width: 32, height: 32) }
                .accessibilityLabel("Post options")
            }
            Text(post.body).font(.subheadline).foregroundStyle(Theme.text).textSelection(.enabled)
            if !post.instruments.isEmpty { Text(post.instruments.map { "$\($0)" }.joined(separator: " ")).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent) }
            HStack(spacing: Space.l) {
                Button(action: like) { Label("\(post.likes)", systemImage: post.liked ? "heart.fill" : "heart") }
                    .foregroundStyle(post.liked ? Theme.pink : Theme.text2)
                    .accessibilityLabel(post.liked ? "Unlike, \(post.likes) likes" : "Like, \(post.likes) likes")
                Button(action: comment) { Label("\(post.comments.count)", systemImage: "bubble.left") }.foregroundStyle(Theme.text2)
                    .accessibilityLabel("Reply, \(post.comments.count) comments")
            }
            .font(.footnote.weight(.semibold)).buttonStyle(.plain)
            ForEach(post.comments) { c in
                HStack(alignment: .top, spacing: 8) {
                    Rectangle().fill(Theme.border).frame(width: 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(c.author.name) · \(Fmt.relative(c.createdAt))").font(.caption.weight(.semibold)).foregroundStyle(Theme.text2)
                        Text(c.body).font(.footnote).foregroundStyle(Theme.text)
                    }
                    Spacer()
                    Menu { Button { reportComment(c) } label: { Label("Report comment", systemImage: "flag") } } label: { Image(systemName: "ellipsis").font(.caption).foregroundStyle(Theme.text3).frame(width: 28, height: 28) }
                        .accessibilityLabel("Comment options")
                }
            }
        }
        .confirmationDialog("Delete this post?", isPresented: $confirmDelete, titleVisibility: .visible) { Button("Delete", role: .destructive, action: delete) }
    }
}

struct Avatar: View {
    let name: String
    var virtual = false
    var body: some View {
        Text(String(name.prefix(1)).uppercased())
            .font(.subheadline.weight(.bold)).foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .background(virtual ? AnyShapeStyle(Theme.ice) : AnyShapeStyle(Theme.gradient), in: Circle())
            .accessibilityHidden(true)
    }
}

struct ComposeView: View {
    let title: String
    let send: (String) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Space.s) {
                TextEditor(text: $text).focused($focused).scrollContentBackground(.hidden)
                    .padding(8).background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: Radius.inner)).frame(minHeight: 160)
                HStack {
                    Text("No contact details, links to paid signals or promotion. Posts are checked automatically.").font(.caption).foregroundStyle(Theme.text3)
                    Spacer()
                    Text("\(text.count)/2000").font(.caption.monospacedDigit()).foregroundStyle(text.count > 2000 ? Theme.down : Theme.text3)
                }
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.down) }
                Spacer()
            }
            .padding(Space.m)
            .background(AppBackground())
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Posting…" : "Post") {
                        busy = true; error = nil
                        Task {
                            defer { busy = false }
                            do { try await send(text.trimmingCharacters(in: .whitespacesAndNewlines)); Haptics.success(); dismiss() }
                            catch { Haptics.error(); self.error = error.localizedDescription }
                        }
                    }
                    .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.count > 2000)
                }
            }
            .onAppear { focused = true }
        }
    }
}

struct ReportView: View {
    let target: ReportTarget
    let done: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reason = "spam"
    @State private var details = ""
    @State private var busy = false
    @State private var error: String?
    static let reasons = [("spam", "Spam or promotion"), ("harassment", "Harassment or bullying"), ("hate", "Hate speech"), ("sexual", "Sexual content"), ("scam", "Scam or fraud"), ("misinformation", "Misleading information"), ("other", "Something else")]

    var body: some View {
        NavigationStack {
            Form {
                Section("Why are you reporting this?") {
                    Picker("Reason", selection: $reason) { ForEach(Self.reasons, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.inline).labelsHidden()
                }
                Section("Details (optional)") { TextField("Anything that helps the moderators", text: $details, axis: .vertical).lineLimit(2...5) }
                Section { Text("Reports are reviewed by the Treidify team, usually within 24 hours. Content reported by several people is hidden automatically.").font(.caption) }
                if let error { Text(error).foregroundStyle(Theme.down) }
            }
            .navigationTitle("Report").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        busy = true
                        Task {
                            defer { busy = false }
                            do {
                                try await APIClient.shared.send(API.report(type: target.type, id: target.id, reason: reason, details: details.isEmpty ? nil : details))
                                Haptics.success(); await done(); dismiss()
                            } catch { self.error = error.localizedDescription }
                        }
                    }
                    .disabled(busy)
                }
            }
        }
    }
}

struct BlockedPeopleView: View {
    @State private var state: Loadable<BlocksResponse> = .idle
    var body: some View {
        ScreenScroll(refresh: load) {
            LoadableView(state: state, retry: load) { b in
                if b.blocked.isEmpty { EmptyStateView(icon: "hand.raised", title: "Nobody blocked", message: "People you block appear here.") }
                else {
                    Card {
                        ForEach(b.blocked) { p in
                            HStack {
                                Avatar(name: p.name)
                                VStack(alignment: .leading) {
                                    Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                                    Text("Blocked \(Fmt.relative(p.at))").font(.caption).foregroundStyle(Theme.text3)
                                }
                                Spacer()
                                Button("Unblock") { Task { try? await APIClient.shared.send(API.unblock(user: p.id)); await load() } }.font(.subheadline.weight(.semibold))
                            }
                        }
                    }
                }
            }
        }
        .screen("Blocked people", large: false)
        .task { await load() }
    }
    private func load() async { await $state.run { try await APIClient.shared.send(API.blocks, as: BlocksResponse.self) } }
}

/// For Treidify staff: open reports with remove, restore or dismiss.
struct ModerationView: View {
    @State private var state: Loadable<ModerationResponse> = .idle
    var body: some View {
        ScreenScroll(refresh: load) {
            LoadableView(state: state, retry: load) { r in
                if r.reports.isEmpty { EmptyStateView(icon: "checkmark.shield", title: "No open reports", message: "All caught up.") }
                ForEach(r.reports) { rep in
                    Card {
                        HStack { Badge(text: rep.reason.capitalized, color: Theme.down); Text(rep.targetType).font(.caption).foregroundStyle(Theme.text3); Spacer(); Text(Fmt.relative(rep.createdAt)).font(.caption).foregroundStyle(Theme.text3) }
                        if let c = rep.content { Text(c.body).font(.subheadline).foregroundStyle(Theme.text); Text("Status: \(c.status)").font(.caption).foregroundStyle(Theme.text3) }
                        if let d = rep.details { Text("“\(d)”").font(.footnote).foregroundStyle(Theme.text2) }
                        HStack {
                            Button("Remove", role: .destructive) { act(rep, "remove") }
                            Spacer()
                            Button("Restore") { act(rep, "restore") }
                            Spacer()
                            Button("Dismiss") { act(rep, "dismiss") }
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
        .screen("Reports", large: false)
        .task { await load() }
    }
    private func load() async { await $state.run { try await APIClient.shared.send(API.moderation, as: ModerationResponse.self) } }
    private func act(_ r: ModerationReport, _ a: String) { Task { try? await APIClient.shared.send(API.moderate(report: r.id, action: a)); await load() } }
}
