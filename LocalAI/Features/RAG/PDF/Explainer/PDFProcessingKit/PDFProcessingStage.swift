import Foundation

/// Progress stages for PDF processing
public enum PDFProcessingStage: Sendable {
    case findingTOC(currentPage: Int, totalPages: Int)
    case extractingChapters
    case mappingPages
    case explainingChapters(current: Int, total: Int)
    case explainingPages(current: Int, total: Int)
    case complete

    public var stageName: String {
        switch self {
        case .findingTOC:
            return "findingTOC"
        case .extractingChapters:
            return "extractingChapters"
        case .mappingPages:
            return "mappingPages"
        case .explainingChapters:
            return "explainingChapters"
        case .explainingPages:
            return "explainingPages"
        case .complete:
            return "complete"
        }
    }

    public var description: String {
        switch self {
        case .findingTOC:
            return "Finding TOC..."
        case .extractingChapters:
            return "Extracting chapter titles"
        case .mappingPages:
            return "Mapping pages to chapters"
        case .explainingChapters:
            return "Explaining chapters..."
        case .explainingPages:
            return "Explaining pages..."
        case .complete:
            return "Complete"
        }
    }
}
