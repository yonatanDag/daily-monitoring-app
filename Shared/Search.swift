import Foundation

extension AppData {
    /// Tasks that hold every word, in the name, the notes, the steps, the name of the list or who has to answer.
    func search(_ text: String) -> [TaskItem] {
        let words = text.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return [] }
        return tasks.filter { task in
            var places = [task.title, task.note, listName(task.listID)] + task.steps.map(\.title)
            if let from = task.waiting?.from { places.append(from) }
            return words.allSatisfy { word in places.contains { $0.localizedStandardContains(word) } }
        }
    }
}
