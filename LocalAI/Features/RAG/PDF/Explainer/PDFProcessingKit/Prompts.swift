import Foundation

/// System instructions for different tasks
public enum SystemInstructions {
    public static let documentAnalyzer = "You are a document analyzer."
    public static let structuredExtractor = "You are a document analyzer that extracts structured information."
    public static let friendlyPodcastNarrator = "You are a friendly podcast narrator."
    public static let friendlyBookNarrator = "You are a friendly narrator explaining books."
}

/// Prompts for LLM interactions
public enum Prompts {
    public static func tocDetection(pageText: String) -> String {
        return """
        Is this a Table of Contents page?

        Answer YES if the page shows:
        - The word "Contents" or "Table of Contents", AND
        - A list of book sections (can include front matter like "Introduction", "Preface" OR chapters like "Chapter 1", "Part I", etc.)

        Answer NO only if it's regular book content (paragraphs of text, stories, explanations).

        Answer only: YES or NO

        Page text:
        \(pageText)
        """
    }

    public static func chapterExtraction(tocText: String) -> String {
        return """
        Extract ONLY the chapter/lecture titles from this Table of Contents.

        Rules:
        - One title per line
        - Remove chapter numbers (Chapter 1, Lecture 2, etc.)
        - Remove page numbers (3, 76, IX, etc.)
        - Combine multi-line titles into single lines
        - Keep only the actual title text

        Table of Contents:
        \(tocText)

        Output (one title per line):
        """
    }

    public static func chapterExplanation(content: String) -> String {
        return """
        Explain the key points in 2-4 sentences as if presenting them to someone unfamiliar with the topic. Be clear and straightforward.

        Rules:
        - Don't use greetings or casual phrases
        - Don't reference the document: no "this section", "the author", "the text"
        - Don't mention the document title or author name
        - Explain the content as if it's information you're conveying

        Text:
        \(content)

        Summary:
        """
    }

    public static func bookIntroduction(title: String, author: String, chapterList: String) -> String {
        if chapterList.isEmpty {
            return """
            Introduce this document in 1-2 sentences, mentioning the title and author.

            Document: "\(title)" by \(author)

            Introduction:
            """
        } else {
            return """
            Introduce what this document covers in 2-3 sentences. Mention the title, author, and main topics based on the sections listed.

            Document: "\(title)" by \(author)
            Sections: \(chapterList)...

            Introduction:
            """
        }
    }

    public static func smallDocumentDescription(title: String, author: String, content: String) -> String {
        return """
        Describe this document in 2-4 sentences. Include what type of document it is (receipt, confirmation, ticket, certificate, article, letter, etc.) and summarize its key information.

        Title: "\(title)"
        Author: \(author)

        Content:
        \(content)

        Description:
        """
    }

    public static func titleAndAuthorExtraction(text: String) -> String {
        return """
        Extract the book title and author from this text. It's usually on the first few pages.

        Return in this format:
        Title: [book title]
        Author: [author name]

        If you can't find the author, just say "Author: Unknown"

        Text:
        \(text)

        Output:
        """
    }
}
