import Skeleton, { SkeletonCircle } from "../Skeleton";

const HEIGHTS = [220, 300, 260, 340, 200, 280, 240, 320, 192, 312, 260, 232];

/** Placeholder for the feed grid: same columns, radius and meta row as FeedCard */
export default function FeedGridSkeleton({ count = 12 }: { count?: number }) {
  return (
    <div className="columns-2 sm:columns-3 lg:columns-4 xl:columns-5 gap-4">
      {Array.from({ length: count }).map((_, i) => (
        <div key={i} className="break-inside-avoid mb-6">
          <div className="rounded-xl overflow-hidden">
            <Skeleton height={HEIGHTS[i % HEIGHTS.length]} radius={0} />
          </div>
          <div className="flex items-center gap-2 mt-2">
            <SkeletonCircle size={24} />
            <div className="flex-1 min-w-0">
              <Skeleton height={10} width="55%" radius={4} />
            </div>
            <Skeleton height={10} width={28} radius={4} />
          </div>
        </div>
      ))}
    </div>
  );
}
