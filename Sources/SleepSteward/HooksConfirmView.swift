import SleepStewardAppCore
import SleepStewardShared
import SwiftUI

/// Shown before the hooks are installed (spec I5): the agents found on this Mac, with the file
/// of each, and which ones already have the hook.
struct HooksConfirmView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            Text("Install the AI agent hooks?")
                .font(.headline)
                .padding(.top, 14)
                .accessibilityAddTraits(.isHeader)
            Text("A small hook lets each agent tell Sleep Steward when a task starts and ends. Your other settings stay as they are, and a backup copy is kept next to each existing file.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            privacy
                .padding(.top, 8)
            VStack(spacing: 0) {
                ForEach(model.agentsFound, id: \.self) { agent in
                    if agent != model.agentsFound.first { Divider().padding(.leading, 40) }
                    row(agent)
                }
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
            .padding(.top, 12)
            HStack(spacing: 14) {
                legend(installed: true)
                legend(installed: false)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.top, 10)
            HStack(spacing: 8) {
                Button { model.confirmAgentHooks = false } label: { Text("Cancel").frame(maxWidth: .infinity) }
                    .keyboardShortcut(.cancelAction)
                Button {
                    model.confirmAgentHooks = false
                    model.setAgentHooks(installed: true)
                } label: { Text("Install Hooks").frame(maxWidth: .infinity) }
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .padding(.top, 18)
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
    }

    private var privacy: some View {
        Button {
            model.showHookPrivacy.toggle()
        } label: {
            HStack(spacing: 4) {
                Text("What do the hooks send?")
                Image(systemName: "info.circle")
            }
        }
        .buttonStyle(.link)
        .font(.callout)
        .popover(isPresented: $model.showHookPrivacy, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Only technical details reach Sleep Steward: the event (task started, ended…), a session identifier, the agent’s process number and the location of its transcript file, to see when it was last written.")
                Text("Your messages and the agent’s answers are never sent or read, and nothing leaves your Mac.")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 260, alignment: .leading)
            .padding(14)
        }
    }

    private func row(_ agent: AgentKind) -> some View {
        let installed = model.agentHookStates[agent] == .installed
        let files = AgentHookTarget.all.filter { $0.agent == agent }.map { "~/" + $0.file }
        return HStack(spacing: 8) {
            AgentIcon(agent: agent)
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: agent.displayName)
                Text(verbatim: files.joined(separator: "\n"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            mark(installed: installed)
                .accessibilityLabel(installed ? Text("Already in place") : Text("Will be added"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    /// The same check mark, grey while the hook is still to come: nothing here invites a click.
    private func mark(installed: Bool) -> some View {
        Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(installed ? AnyShapeStyle(.green) : AnyShapeStyle(.gray))
    }

    private func legend(installed: Bool) -> some View {
        HStack(spacing: 4) {
            mark(installed: installed).accessibilityHidden(true)
            installed ? Text("Already in place") : Text("Will be added")
        }
    }
}
